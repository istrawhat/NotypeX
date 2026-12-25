import AppKit
import AVFoundation
import ServiceManagement
import SwiftUI

/// Orchestrates the dictation pipeline:
/// hotkey down → record + stream into the engine → hotkey up → finish → (optional) AI pass →
/// paste into the focused text field, or show a card with the text when there isn't one.
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    enum Phase: Equatable {
        case idle, listening, transcribing
        case notice(String) // transient success/info message in the HUD
        case error(String)
    }

    @Published var phase: Phase = .idle
    @Published var level: Float = 0
    /// Rolling history of recent levels so the HUD waveform scrolls like a live voice.
    @Published var levels: [Float] = Array(repeating: 0, count: AppState.waveformBars)
    /// What the streaming engine has heard so far, shown live in the HUD.
    @Published var liveText = ""
    /// Past dictations, newest first, with when and how long, for History and the stats.
    @Published private(set) var entries: [DictationEntry] = AppState.loadEntries() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(entries), forKey: "history.v2") }
    }
    var history: [String] { entries.map(\.text) }
    /// Lifetime totals (kept when history is cleared).
    @Published private(set) var stats: DictationStats = AppState.loadStats() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(stats), forKey: "stats") }
    }

    func clearHistory() { entries.removeAll() }

    func deleteEntry(_ entry: DictationEntry) { entries.removeAll { $0.id == entry.id } }
    var lastTranscript: String { history.first ?? "" }
    /// The history entry just copied from the menu bar, for a brief "Copied" tick.
    @Published var justCopied: String?

    // Live permission / readiness status, polled so the UI updates the moment the user grants access.
    @Published private(set) var micGranted = Permissions.microphoneGranted
    @Published private(set) var accessibilityGranted = Permissions.accessibilityGranted
    @Published private(set) var hotkeyActive = false
    @Published private(set) var globeKeyAction = Permissions.globeKeyAction
    func markReadyForPreview() { hotkeyActive = true }
    var isReady: Bool { micGranted && accessibilityGranted && hotkeyActive }

    @Published var hotkey: Hotkey = AppState.loadHotkey() {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(hotkey), forKey: "hotkey.v2")
            hotkeyMonitor.setHotkey(hotkey)
        }
    }
    @Published private(set) var isRecordingHotkey = false

    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled {
        didSet {
            do {
                if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                Log.app.error("Launch at login: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    static let waveformBars = 18
    static let historyLimit = 200

    // @AppStorage inside an ObservableObject doesn't publish by itself, hence the willSets.
    @AppStorage("language") var language: DictationLanguage = .banglaScript {
        willSet { objectWillChange.send() }
        didSet { prewarm() }
    }
    @AppStorage("engine") var engine: EngineKind = .apple {
        willSet { objectWillChange.send() }
        didSet { prewarm() }
    }
    @AppStorage("polishEnabled") var polishEnabled = false { willSet { objectWillChange.send() } }
    @AppStorage("soundsEnabled") var soundsEnabled = true { willSet { objectWillChange.send() } }
    @AppStorage("appearance") var appearance: AppearanceMode = .system {
        willSet { objectWillChange.send() }
        didSet { NSApp.appearance = appearance.nsAppearance }
    }
    @AppStorage("shortcutMode") var shortcutMode: ShortcutMode = .hold { willSet { objectWillChange.send() } }
    @AppStorage("doubleTapLock") var doubleTapLock = true { willSet { objectWillChange.send() } }
    @AppStorage("pasteLastEnabled") var pasteLastEnabled = true {
        willSet { objectWillChange.send() }
        didSet { hotkeyMonitor.pasteLastEnabled = pasteLastEnabled }
    }
    @AppStorage("historyRetention") var historyRetention: HistoryRetention = .forever {
        willSet { objectWillChange.send() }
        didSet { pruneHistory() }
    }
    /// Who does AI cleanup: Claude or Gemini (need a key), or a small model on this Mac.
    @AppStorage("cleanupEngine") var cleanupEngine: CleanupEngine = .claude {
        willSet { objectWillChange.send() }
        didSet { if cleanupEngine == .local { LocalCleanup.shared.prepare() } else { LocalCleanup.shared.stopServer() } }
    }
    /// Default writing style; an app rule can override it.
    @AppStorage("writingStyle") var writingStyle: WritingStyle = .asSpoken { willSet { objectWillChange.send() } }
    @AppStorage("polishModel") var polishModel = "claude-haiku-5-5" { willSet { objectWillChange.send() } }
    /// Select text, hold the shortcut and say how to change it.
    @AppStorage("editMode") var editMode = true { willSet { objectWillChange.send() } }
    /// Send a little text from around the cursor along with the dictation, to spell names right.
    @AppStorage("useNearbyText") var useNearbyText = false { willSet { objectWillChange.send() } }
    /// Go back to the field where the dictation started before pasting.
    @AppStorage("pasteWhereStarted") var pasteWhereStarted = false { willSet { objectWillChange.send() } }
    @AppStorage("groqModel") var groqModel = "whisper-large-v3" { willSet { objectWillChange.send() } }
    @AppStorage("geminiCleanupModel") var geminiCleanupModel = "gemini-3.5-flash-lite" { willSet { objectWillChange.send() } }
    @AppStorage("geminiModel") var geminiModel = "gemini-3.8-flash" { willSet { objectWillChange.send() } }

    private let recorder = AudioRecorder()
    private let hotkeyMonitor = HotkeyMonitor()
    private let hud = HUDController()
    private let card = TranscriptCardController()
    private var session: DictationSession?
    private var sessionEngine: EngineKind = .apple
    private var recordingStartedAt: Date?
    private var statusTimer: Timer?
    /// Recording continues without holding the key (Toggle mode, or a double-tap lock).
    @Published private(set) var handsFree = false
    private var lastQuickTap: Date?
    /// The app in front when dictation started: where the text goes, and whose rule applies.
    private var targetApp: (bundleID: String, name: String)?

    /// The field that had focus when dictation started.
    private var focusTarget: FocusTarget?
    /// This recording is an instruction for the selected text, not text to type.
    @Published private(set) var isEditing = false

    /// Presses shorter than this are treated as accidental and discarded.
    private let minimumHold: TimeInterval = 0.25

    func start() {
        NSApp.appearance = appearance.nsAppearance
        polishModel = AIModels.normalizedClaude(polishModel)
        geminiModel = AIModels.normalizedGemini(geminiModel)
        recorder.onLevel = { [weak self] level in
            guard let self else { return }
            self.level = level
            self.levels.removeFirst()
            self.levels.append(level)
        }
        hotkeyMonitor.onPress = { [weak self] in self?.hotkeyPressed() }
        hotkeyMonitor.onRelease = { [weak self] in self?.hotkeyReleased() }
        hotkeyMonitor.onInterrupt = { [weak self] in self?.endDictation(discard: true) }
        hotkeyMonitor.onLock = { [weak self] in
            guard let self, self.phase == .listening, self.shortcutMode == .hold, self.doubleTapLock else { return false }
            self.handsFree = true
            return true
        }
        hotkeyMonitor.onEscape = { [weak self] in self?.endDictation(discard: true) }
        hotkeyMonitor.onPasteLast = { [weak self] in self?.pasteLast() }
        hotkeyMonitor.pasteLastEnabled = pasteLastEnabled
        pruneHistory()
        hotkeyMonitor.onActiveChange = { [weak self] active in self?.hotkeyActive = active }
        hotkeyMonitor.start(hotkey: hotkey)

        statusTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshStatus() }
        }
        if let app = NSWorkspace.shared.frontmostApplication { FocusInspector.wake(app) }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            MainActor.assumeIsolated { FocusInspector.wake(app) }
        }
        prewarm()
        _ = APIKeys.shared // checks the saved Claude key once at launch
        Log.app.notice("NotypeX started. mic=\(self.micGranted) ax=\(self.accessibilityGranted)")
    }

    private func refreshStatus() {
        let mic = Permissions.microphoneGranted, ax = Permissions.accessibilityGranted
        if mic != micGranted { micGranted = mic }
        if ax != accessibilityGranted {
            accessibilityGranted = ax
            Log.app.notice("Accessibility changed: \(ax)")
            if ax && !hotkeyActive { hotkeyMonitor.start(hotkey: hotkey) }
        }
        let globe = Permissions.globeKeyAction
        if globe != globeKeyAction { globeKeyAction = globe }
    }

    /// Loads the on-device model ahead of time so the first dictation is as fast as the rest.
    private func prewarm() {
        if effectiveEngine == .parakeet, Parakeet.shared.isDownloaded { Parakeet.shared.prepare() }
        if cleanupEngine == .local, polishEnabled { LocalCleanup.shared.prepare() }
        guard effectiveEngine == .apple else { return }
        let locale = language.locale
        Task.detached(priority: .utility) { await AppleSpeechEngine.prewarm(locale: locale) }
    }

    // MARK: Hotkey

    func recordHotkey() {
        isRecordingHotkey = true
        hotkeyMonitor.record { [weak self] recorded in
            guard let self else { return }
            self.isRecordingHotkey = false
            if let recorded { self.hotkey = recorded }
        }
    }

    func cancelHotkeyRecording() {
        hotkeyMonitor.cancelRecording()
    }

    private static func loadEntries() -> [DictationEntry] {
        if let data = UserDefaults.standard.data(forKey: "history.v2"),
           let entries = try? JSONDecoder().decode([DictationEntry].self, from: data) {
            return entries
        }
        // Migrate the earlier plain-text history.
        return (UserDefaults.standard.stringArray(forKey: "history") ?? [])
            .map { DictationEntry(text: $0, date: Date(), seconds: 0) }
    }

    private static func loadStats() -> DictationStats {
        UserDefaults.standard.data(forKey: "stats")
            .flatMap { try? JSONDecoder().decode(DictationStats.self, from: $0) } ?? DictationStats()
    }

    private static func loadHotkey() -> Hotkey {
        if let data = UserDefaults.standard.data(forKey: "hotkey.v2"),
           let hotkey = try? JSONDecoder().decode(Hotkey.self, from: data) {
            return hotkey
        }
        // Migrate the earlier preset picker.
        switch UserDefaults.standard.string(forKey: "hotkey") {
        case "rightOption": return .rightOption
        case "rightCommand": return .rightCommand
        default: return .fn
        }
    }

    // MARK: Dictation

    /// Hold: press starts, release finishes; a quick double tap locks it hands-free.
    /// Toggle: each press starts or finishes.
    private func hotkeyPressed() {
        if phase == .listening && (handsFree || shortcutMode == .toggle) {
            endDictation(force: true)
            return
        }
        let doubleTap = shortcutMode == .hold && doubleTapLock
            && lastQuickTap.map { Date().timeIntervalSince($0) < 0.45 } == true
        lastQuickTap = nil
        beginDictation()
        if phase == .listening && (shortcutMode == .toggle || doubleTap) {
            handsFree = true
        }
    }

    private func hotkeyReleased() {
        guard shortcutMode == .hold, !handsFree, phase == .listening else { return }
        if let started = recordingStartedAt, Date().timeIntervalSince(started) < minimumHold {
            lastQuickTap = Date() // first half of a possible double tap
        }
        endDictation()
    }

    /// ⌥⇧V: types the last dictation again.
    func pasteLast() {
        guard phase != .listening, let last = entries.first?.text else { return }
        let echoInFront = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Bundle.main.bundleIdentifier
        if accessibilityGranted && !echoInFront {
            Task { await TextInserter.insert(last) }
        } else {
            card.show(last)
        }
    }

    private func pruneHistory() {
        guard let maxAge = historyRetention.maxAge else { return }
        let cutoff = Date().addingTimeInterval(-maxAge)
        if entries.contains(where: { $0.date < cutoff }) { entries.removeAll { $0.date < cutoff } }
    }

    /// Click-to-talk from the menu bar: works even without the hotkey.
    func toggleDictation() {
        if phase == .listening {
            endDictation(force: true)
        } else {
            beginDictation()
        }
    }

    /// Banglish is what Apple's on-device Bengali model writes natively. ElevenLabs and Groq
    /// return Bengali script, which Claude or Gemini then romanizes; without a key, use on-device.
    var effectiveEngine: EngineKind {
        if engine == .parakeet && language != .english { return .apple } // Parakeet is English only
        return language == .banglish && engine.writesBengaliScript && !hasAIKey ? .apple : engine
    }

    /// Whether the chosen engine can run now; if not, dictation falls back to On-device.
    var engineIsSetUp: Bool {
        switch effectiveEngine {
        case .apple: true
        case .parakeet: Parakeet.shared.isDownloaded
        case .groq: SecretStore.get(.groq) != nil
        case .elevenlabs: SecretStore.get(.elevenlabs) != nil
        case .gemini: SecretStore.get(.gemini) != nil
        }
    }

    private func beginDictation() {
        guard phase != .listening, phase != .transcribing else { return }
        guard micGranted else {
            Permissions.requestMicrophone()
            fail("Allow microphone access for NotypeX")
            return
        }
        card.hide()
        if let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier != Bundle.main.bundleIdentifier,
           let bundleID = app.bundleIdentifier {
            targetApp = (bundleID, app.localizedName ?? bundleID)
        } else {
            targetApp = nil
        }
        focusTarget = accessibilityGranted ? FocusTarget.capture(selection: editMode, nearby: useNearbyText) : nil
        isEditing = focusTarget?.selection != nil
        let session: DictationSession
        do {
            sessionEngine = effectiveEngine
            let engineSession = try makeEngine(sessionEngine).makeSession()
            // Cloud engines get live words in the pill from the on-device engine while they work.
            session = sessionEngine == .apple ? engineSession
                : PreviewedSession(final: engineSession, preview: AppleSpeechEngine(locale: language.locale).makeSession())
        } catch {
            fail(error.localizedDescription)
            return
        }
        liveText = ""
        session.onPartial = { [weak self] text in
            guard let self, self.phase == .listening || self.phase == .transcribing else { return }
            // The on-device model hears Banglish; preview it in the script the user will get.
            self.liveText = self.language == .banglaScript ? BanglishConverter.convert(text) : text
        }
        recorder.onBuffer = { buffer in session.feed(buffer) }
        do {
            try recorder.start()
        } catch {
            recorder.onBuffer = nil
            session.cancel()
            fail("Mic error: \(error.localizedDescription)")
            return
        }
        self.session = session
        recordingStartedAt = Date()
        hotkeyMonitor.escapeCancels = true
        phase = .listening
        play("Tink")
        hud.show(state: self)
    }

    /// `discard`: throw the recording away (the hotkey turned out to be part of a shortcut).
    private func endDictation(force: Bool = false, discard: Bool = false) {
        guard phase == .listening, let session else { return }
        let duration = recordingStartedAt.map { Date().timeIntervalSince($0) } ?? 0
        let url = recorder.stop()
        recorder.onBuffer = nil
        self.session = nil
        hotkeyMonitor.escapeCancels = false
        handsFree = false
        level = 0
        levels = Array(repeating: 0, count: Self.waveformBars)

        if discard || (!force && duration < minimumHold) {
            session.cancel()
            try? FileManager.default.removeItem(at: url)
            phase = .idle
            hud.hide()
            return
        }

        play("Pop")
        phase = .transcribing
        Task { await process(session, recording: url, duration: duration) }
    }

    private func process(_ session: DictationSession, recording url: URL, duration: TimeInterval) async {
        defer { try? FileManager.default.removeItem(at: url) }
        let started = Date()
        do {
            let raw = try await session.finish(recording: url).trimmingCharacters(in: .whitespacesAndNewlines)
            if isEditing, let target = focusTarget, let selection = target.selection {
                try await edit(selection, instruction: raw, target: target)
                return
            }
            let transcribed = Date()
            let text = await postProcess(raw)
            Log.app.notice("""
                Transcribed \(text.count) chars: engine \(Int(transcribed.timeIntervalSince(started) * 1000))ms, \
                total \(Int(Date().timeIntervalSince(started) * 1000))ms
                """)

            guard !text.isEmpty else {
                notify("Didn't catch that")
                return
            }
            let entry = DictationEntry(text: text, date: Date(), seconds: duration,
                                       raw: raw == text ? nil : raw, app: targetApp?.name,
                                       engine: sessionEngine.shortName)
            pruneHistory()
            entries.insert(entry, at: 0)
            if entries.count > Self.historyLimit { entries.removeLast(entries.count - Self.historyLimit) }
            stats.add(entry)
            await deliver(text)
            if let failure = aiFailure {
                aiFailure = nil
                notify(failure)
            }
        } catch {
            Log.app.error("Dictation failed: \(error.localizedDescription, privacy: .public)")
            fail(error.localizedDescription)
        }
    }

    /// Edit Mode: rewrites the selection as spoken. On any failure the user's text stays as it was.
    private func edit(_ selection: String, instruction: String, target: FocusTarget) async throws {
        let instruction = Vocabulary.shared.applyReplacements(instruction)
        guard !instruction.isEmpty else {
            notify("Didn't catch that")
            return
        }
        let bengali = BanglishConverter.containsBengaliScript(selection + instruction)
        let claude = SecretStore.get(.anthropic), gemini = SecretStore.get(.gemini)
        let useLocal = cleanupEngine == .local && LocalCleanup.shared.isUsable
            && !(bengali && (claude != nil || gemini != nil))
        let result: String
        if useLocal {
            result = try await TextEditor.withLocalModel(selection: selection, instruction: instruction)
        } else if let gemini, cleanupEngine == .gemini || claude == nil {
            result = try await TextEditor.withGemini(selection: selection, instruction: instruction,
                                                     apiKey: gemini, model: geminiCleanupModel)
        } else if let claude {
            result = try await TextEditor.withClaude(selection: selection, instruction: instruction,
                                                     apiKey: claude, model: polishModel)
        } else {
            throw EchoError.editNeedsAI
        }
        if result == selection.trimmingCharacters(in: .whitespacesAndNewlines) {
            notify(useLocal ? "No change. Claude or Gemini handle harder edits" : "Nothing needed changing")
            return
        }
        if pasteWhereStarted { _ = await target.refocus() }
        phase = .idle
        hud.hide()
        if target.isFocused && target.selectionUnchanged {
            await TextInserter.insert(result)
        } else {
            card.show(result, title: "Your selection changed, so nothing was replaced")
        }
    }

    /// The style for the app in front: its rule, else the default.
    private var currentStyle: String? {
        AppRules.shared.rule(for: targetApp?.bundleID)?.styleNote ?? writingStyle.note
    }

    private var currentCleanup: Bool {
        let rule = AppRules.shared.rule(for: targetApp?.bundleID)
        return rule?.cleanup == .on || (rule?.cleanup != .off && polishEnabled)
    }

    /// Cleanup and/or Banglish → বাংলা. Falls back to the offline converter if the AI call fails,
    /// so a network hiccup never loses the dictation.
    private func postProcess(_ text: String) async -> String {
        let vocabulary = Vocabulary.shared
        let text = vocabulary.applyReplacements(text)
        guard !text.isEmpty, sessionEngine != .gemini else { return text } // Gemini did it all in one pass
        let cleanup = currentCleanup
        let writesBengali = BanglishConverter.containsBengaliScript(text)
        let needsScript = language == .banglaScript && !writesBengali
        // Engines that hear Bengali directly may spell English words in Bengali letters.
        let englishToLatin = language == .banglaScript && writesBengali && sessionEngine != .apple
        let toBanglish = language == .banglish && writesBengali
        let style = currentStyle
        let processor = makeProcessor(needsBengali: needsScript || englishToLatin || writesBengali)
        guard cleanup || needsScript || toBanglish || (processor != nil && (englishToLatin || style != nil)) else { return text }

        if let processor {
            do {
                let pass = TextPass(cleanup: cleanup, toBengaliScript: needsScript, englishToLatin: englishToLatin,
                                    toBanglish: toBanglish, nearby: focusTarget?.nearby, style: style, vocabulary: vocabulary.promptNote)
                return vocabulary.applyReplacements(try await processor.process(text, pass: pass))
            } catch {
                Log.app.error("AI pass failed: \(error.localizedDescription, privacy: .public)")
                if case EchoError.http(let status, let body) = error {
                    struct APIError: Decodable { struct Detail: Decodable { let message: String }; let error: Detail }
                    let reason = (try? JSONDecoder().decode(APIError.self, from: Data(body.utf8)))?.error.message
                    let service = processor is GeminiPolisher ? "Gemini" : processor is LocalPolisher ? "On this Mac" : "Claude"
                    aiFailure = status == 401 ? "\(service) key rejected. See Settings → API keys"
                        : "\(service): \(reason ?? "error \(status)")"
                } else if cleanupEngine == .local {
                    aiFailure = "Local cleanup didn't run (basic cleanup used)"
                } else {
                    aiFailure = "Couldn't reach the cleanup service (offline spelling used)"
                }
            }
        }
        let converted = needsScript ? BanglishConverter.convert(text) : text
        return cleanup ? OfflineCleanup.clean(converted) : converted
    }

    /// Set when the AI pass failed; shown after the (offline-processed) text is delivered.
    private var aiFailure: String?

    /// Cached so views don't read the key file on every redraw.
    @Published private(set) var hasAIKey = SecretStore.get(.anthropic) != nil || SecretStore.get(.gemini) != nil

    /// Result of checking the saved Claude key (set by `APIKeys`), shown in the popover when
    /// something's wrong.
    @Published var claudeKeyCheck: KeyCheck = .none

    func refreshKeys() {
        hasAIKey = SecretStore.get(.anthropic) != nil || SecretStore.get(.gemini) != nil
    }

    private func deliver(_ text: String) async {
        if pasteWhereStarted, accessibilityGranted, let focusTarget, !(await focusTarget.refocus()) {
            phase = .idle
            hud.hide()
            card.show(text, title: "The field you started in is gone. Here's what you said")
            return
        }
        phase = .idle
        hud.hide()
        guard accessibilityGranted else {
            // Can't synthesize ⌘V without Accessibility; show the text to copy instead.
            card.show(text)
            return
        }
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Bundle.main.bundleIdentifier {
            if !TextInserter.insertIntoOwnWindow(text) { card.show(text) }
            return
        }
        switch await FocusInspector.inspect() {
        case .textField:
            await TextInserter.insert(text)
        case .unsure:
            await TextInserter.insert(text)
            // The paste may have gone nowhere, so keep the text on screen to copy.
            card.show(text, title: "Couldn't find a text field. Not pasted? Copy it here", seconds: 10)
        case .notText:
            card.show(text)
        }
    }

    private func makeEngine(_ kind: EngineKind) throws -> TranscriptionEngine {
        switch kind {
        case .apple:
            return AppleSpeechEngine(locale: language.locale, contextualStrings: Vocabulary.shared.termList)
        case .parakeet:
            guard Parakeet.shared.isDownloaded else { throw EchoError.parakeetNotDownloaded }
            return ParakeetEngine()
        case .elevenlabs:
            guard let key = SecretStore.get(.elevenlabs) else { throw EchoError.missingAPIKey("ElevenLabs") }
            return ElevenLabsEngine(apiKey: key, language: language.whisperCode, keyterms: Vocabulary.shared.termList)
        case .groq:
            guard let key = SecretStore.get(.groq) else { throw EchoError.missingAPIKey("Groq") }
            return GroqEngine(apiKey: key, model: groqModel, language: language.whisperCode,
                              vocabulary: Vocabulary.shared.termList)
        case .gemini:
            guard let key = SecretStore.get(.gemini) else { throw EchoError.missingAPIKey("Gemini") }
            return GeminiEngine(apiKey: key, model: geminiModel, language: language, cleanup: currentCleanup,
                                vocabulary: Vocabulary.shared.promptNote, style: isEditing ? nil : currentStyle,
                                nearby: isEditing ? nil : focusTarget?.nearby)
        }
    }

    /// A cloud model by the user's choice, falling back to the other one if only that has a key.
    private func cloudProcessor() -> TextProcessor? {
        let claude = SecretStore.get(.anthropic).map { AnthropicPolisher(apiKey: $0, model: polishModel) as TextProcessor }
        let gemini = SecretStore.get(.gemini).map { GeminiPolisher(apiKey: $0, model: geminiCleanupModel) as TextProcessor }
        return cleanupEngine == .gemini ? gemini ?? claude : claude ?? gemini
    }

    /// The chosen cleanup model. Bengali goes to a cloud model when there's a key, because the
    /// small local models spell বাংলা poorly.
    private func makeProcessor(needsBengali: Bool = false) -> TextProcessor? {
        guard cleanupEngine == .local else { return cloudProcessor() }
        if needsBengali, let cloud = cloudProcessor() { return cloud }
        return LocalCleanup.shared.isUsable ? LocalPolisher() : cloudProcessor()
    }

    // MARK: Helpers

    func copyToClipboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        justCopied = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            if self?.justCopied == text { self?.justCopied = nil }
        }
    }

    private func play(_ sound: String) {
        guard soundsEnabled else { return }
        NSSound(named: NSSound.Name(sound))?.play()
    }

    private func notify(_ message: String) {
        showTransient(.notice(message))
    }

    private func fail(_ message: String) {
        play("Basso")
        showTransient(.error(message))
    }

    private func showTransient(_ transient: Phase) {
        phase = transient
        hud.show(state: self)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, self.phase == transient else { return }
            self.phase = .idle
            self.hud.hide()
        }
    }
}

struct DictationEntry: Codable, Equatable, Identifiable {
    var id = UUID()
    let text: String
    let date: Date
    /// How long the hotkey was held.
    let seconds: TimeInterval
    /// What the engine heard, when cleanup changed it.
    var raw: String?
    /// The app the text went to, and the engine that heard it.
    var app: String?
    var engine: String?

    var words: Int { text.split(whereSeparator: \.isWhitespace).count }
}

struct DictationStats: Codable, Equatable {
    var words = 0
    var dictations = 0
    var seconds: TimeInterval = 0

    mutating func add(_ entry: DictationEntry) {
        words += entry.words
        dictations += 1
        seconds += entry.seconds
    }

    /// Speaking speed in words per minute.
    var wordsPerMinute: Int { seconds > 0 ? Int(Double(words) / (seconds / 60)) : 0 }

    /// Minutes saved versus typing the same words at 40 wpm.
    var minutesSaved: Int { max(0, Int(Double(words) / 40 - seconds / 60)) }
}

enum EngineKind: String, CaseIterable, Identifiable {
    case apple, parakeet, groq, elevenlabs, gemini

    /// Hears Bengali but always writes it in Bengali script.
    var writesBengaliScript: Bool { self == .elevenlabs || self == .groq }
    var id: String { rawValue }

    var label: String {
        switch self {
        case .apple: "On-device · fastest, free, private"
        case .parakeet: "Parakeet (NVIDIA) · English, offline"
        case .elevenlabs: "ElevenLabs Scribe · best বাংলা accuracy"
        case .groq: "Groq Whisper · fast, free tier"
        case .gemini: "Gemini · most accurate বাংলা"
        }
    }
}

enum DictationLanguage: String, CaseIterable, Identifiable {
    // Raw values are persisted; "bengali" was the earlier single Bengali option.
    case banglaScript = "bengali", banglish, english, system
    var id: String { rawValue }

    var label: String {
        switch self {
        case .banglaScript: "Auto: বাংলা + English"
        case .banglish: "Auto: Banglish + English"
        case .english: "English only"
        case .system: "System language"
        }
    }

    var shortLabel: String {
        switch self {
        case .banglaScript: "বাংলা + EN"
        case .banglish: "Banglish"
        case .english: "English"
        case .system: "System"
        }
    }

    /// Locale for Apple's on-device SpeechTranscriber. Its bn_IN model writes romanized Bengali.
    var locale: Locale {
        switch self {
        case .banglaScript, .banglish: Locale(identifier: "bn_IN")
        case .english: Locale(identifier: "en_US")
        case .system: .current
        }
    }

    /// ISO-639-1 hint for Whisper-style APIs; nil lets the model auto-detect.
    var whisperCode: String? {
        switch self {
        case .banglaScript, .banglish: "bn"
        case .english: "en"
        case .system: nil
        }
    }
}

enum EchoError: LocalizedError {
    case missingAPIKey(String)
    case http(Int, String)
    case unsupportedLanguage(String)
    case parakeetNotDownloaded
    case localCleanupUnavailable
    case selectionTooLong, editIncomplete, editNeedsAI

    var errorDescription: String? {
        switch self {
        case .missingAPIKey(let what): "Add a \(what) API key in Settings"
        case .http(let code, let body): "API error \(code): \(body.prefix(120))"
        case .parakeetNotDownloaded: "Download the Parakeet model in Models"
        case .selectionTooLong: "That selection is too long to edit. Your text is unchanged"
        case .editIncomplete: "The edit came back incomplete. Your text is unchanged"
        case .editNeedsAI: "Editing needs a Claude or Gemini key, or a model on this Mac"
        case .localCleanupUnavailable: "The cleanup model on this Mac isn't running"
        case .unsupportedLanguage(let id): "On-device engine doesn't support \(id). Try a cloud engine."
        }
    }
}

extension EngineKind {
    var shortName: String {
        switch self {
        case .apple: "On-device"
        case .parakeet: "Parakeet"
        case .elevenlabs: "ElevenLabs Scribe"
        case .gemini: "Gemini"
        case .groq: "Groq Whisper"
        }
    }
}

enum CleanupEngine: String, CaseIterable, Identifiable {
    case claude, gemini, local
    var id: String { rawValue }
    var label: String {
        switch self {
        case .claude: "Claude"
        case .gemini: "Gemini"
        case .local: "On this Mac"
        }
    }
}
