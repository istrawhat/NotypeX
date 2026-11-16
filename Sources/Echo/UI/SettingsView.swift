import SwiftUI

/// The ⌘, Settings window. Same content as the Settings page in the main window.
struct SettingsView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView {
            SettingsPage()
                .padding(28)
        }
        .frame(width: 640, height: 640)
        .background(Brand.cream)
    }
}

/// All settings as branded cards (not the stock macOS form).
struct SettingsPage: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var keys = APIKeys.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageTitle(title: "Settings", subtitle: "Tune how Echo listens and writes.")

            SettingsCard(icon: "keyboard", title: "Shortcut",
                         subtitle: "Esc cancels a recording at any time.") {
                ShortcutRecorder()
                SettingRow(title: "Mode") {
                    Picker("", selection: $state.shortcutMode) {
                        ForEach(ShortcutMode.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 300)
                }
                if state.shortcutMode == .hold {
                    SettingRow(title: "Double-tap to lock", detail: "Tap the shortcut twice to keep recording hands-free; press once more to finish") {
                        Toggle("", isOn: $state.doubleTapLock).toggleStyle(.switch).labelsHidden().tint(Brand.teal)
                    }
                }
                SettingRow(title: "Paste last dictation", detail: "Types your previous dictation again, in any app") {
                    HStack(spacing: 10) {
                        Keycap(text: "⌥⇧V")
                        Toggle("", isOn: $state.pasteLastEnabled).toggleStyle(.switch).labelsHidden().tint(Brand.teal)
                    }
                }
            }

            SettingsCard(icon: "character.bubble", title: "Language", subtitle: languageNote) {
                SettingRow(title: "Dictation language") {
                    Picker("", selection: $state.language) {
                        ForEach(DictationLanguage.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 240)
                }
            }

            SettingsCard(icon: "waveform", title: "Speech recognition", subtitle: engineNote) {
                SettingRow(title: "Engine") {
                    Picker("", selection: $state.engine) {
                        ForEach(EngineKind.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 280)
                }
                switch state.engine {
                case .apple:
                    EmptyView()
                case .parakeet:
                    ParakeetSection(parakeet: Parakeet.shared, englishOnly: state.language != .english)
                case .elevenlabs:
                    SettingRow(title: "ElevenLabs API key", detail: "elevenlabs.io → Developers → API Keys") {
                        SecureField("", text: $keys.elevenlabs).textFieldStyle(.roundedBorder).frame(width: 280)
                    }
                case .whisperLocal:
                    WhisperModelSection(whisper: LocalWhisper.shared)
                case .gemini:
                    SettingRow(title: "Gemini API key") {
                        SecureField("", text: $keys.gemini).textFieldStyle(.roundedBorder).frame(width: 280)
                    }
                    SettingRow(title: "Model") {
                        Picker("", selection: $state.geminiModel) {
                            ForEach(AIModels.gemini, id: \.id) { Text($0.label).tag($0.id) }
                        }
                        .labelsHidden()
                        .frame(width: 280)
                    }
                case .cloud:
                    SettingRow(title: "Base URL") {
                        TextField("", text: $state.cloudBaseURL).textFieldStyle(.roundedBorder).frame(width: 280)
                    }
                    SettingRow(title: "Model") {
                        TextField("", text: $state.cloudModel).textFieldStyle(.roundedBorder).frame(width: 280)
                    }
                    SettingRow(title: "API key") {
                        SecureField("", text: $keys.cloudSTT).textFieldStyle(.roundedBorder).frame(width: 280)
                    }
                }
            }

            SettingsCard(icon: "sparkles", title: "AI cleanup",
                         subtitle: keys.anthropic.isEmpty
                            ? "Without a key, a basic offline pass removes hesitation sounds and stutters. Add your Claude key for the full cleanup and accurate বাংলা spelling."
                            : "Claude removes fillers, stutters and spoken corrections, and fixes বাংলা spelling and যুক্তাক্ষর.") {
                SettingRow(title: "Clean up dictation", detail: "Fillers, stutters, “no wait…” corrections") {
                    Toggle("", isOn: $state.polishEnabled).toggleStyle(.switch).labelsHidden().tint(Brand.teal)
                }
                SettingRow(title: "Anthropic API key") {
                    VStack(alignment: .trailing, spacing: 4) {
                        SecureField("sk-ant-api…", text: $keys.anthropic).textFieldStyle(.roundedBorder).frame(width: 280)
                        KeyStatusLine(check: keys.anthropicCheck)
                    }
                }
                SettingRow(title: "Workspace ID", detail: "Only if Anthropic asks for it") {
                    TextField("wrkspc_…", text: $keys.workspaceID).textFieldStyle(.roundedBorder).frame(width: 280)
                }
                SettingRow(title: "Model") {
                    Picker("", selection: $state.polishModel) {
                        ForEach(AIModels.claude, id: \.id) { Text($0.label).tag($0.id) }
                    }
                    .labelsHidden()
                    .frame(width: 280)
                }
            }

            SettingsCard(icon: "slider.horizontal.3", title: "General") {
                SettingRow(title: "Appearance") {
                    Picker("", selection: $state.appearance) {
                        ForEach(AppearanceMode.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 240)
                }
                SettingRow(title: "Launch Echo at login") {
                    Toggle("", isOn: $state.launchAtLogin).toggleStyle(.switch).labelsHidden().tint(Brand.teal)
                }
                SettingRow(title: "Keep history", detail: "Older dictations are deleted automatically") {
                    Picker("", selection: $state.historyRetention) {
                        ForEach(HistoryRetention.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 140)
                }
                SettingRow(title: "Start and stop sounds") {
                    Toggle("", isOn: $state.soundsEnabled).toggleStyle(.switch).labelsHidden().tint(Brand.teal)
                }
                SettingRow(title: "Permissions", detail: "Microphone and Accessibility") {
                    Button("Open Setup") { OnboardingController.shared.show() }
                        .buttonStyle(OutlineButtonStyle())
                }
            }
        }
        .frame(maxWidth: 640, alignment: .leading)
    }

    private var languageNote: String {
        switch state.language {
        case .banglaScript:
            let auto = "Speak Bengali, English or both: English stays English, Bengali is written in বাংলা. "
            if state.engine == .gemini { return auto + "Gemini writes it directly." }
            return auto + (keys.anthropicCheck == .valid
                ? "Claude fixes spelling and যুক্তাক্ষর."
                : "Without a working Claude key the spelling is approximate.")
        case .banglish:
            return "Speak Bengali, English or both. Bengali is written in English letters, e.g. “amar sonar bangla”."
        case .english, .system:
            return "Echo writes exactly what you say."
        }
    }

    private var engineNote: String {
        switch state.engine {
        case .apple: "Transcribes while you talk, so text is ready the moment you let go. Works offline. Its Bengali is weak: it only writes Banglish, which Claude then has to guess from."
        case .parakeet: "NVIDIA's Parakeet Unified English, on your Mac's Neural Engine: offline and private, about 50 ms after you let go. English only; live words still come from On-device. Licensed by NVIDIA Corporation under the NVIDIA Open Model License."
        case .elevenlabs: "Sends your audio to ElevenLabs after you let go and writes বাংলা directly. The most accurate for Bengali in published benchmarks; about 1–2 seconds. Live words still come from On-device. Paid per minute of audio."
        case .whisperLocal: state.language == .english
            ? "Runs OpenAI's Whisper on your Mac's Neural Engine: offline and private. It starts after you let go, so it's slower than On-device."
            : "Not recommended for বাংলা: in tests on this Mac, Whisper's Bengali was garbled and took 7–40 s per sentence. Banglish always uses On-device."
        case .gemini: "Sends audio to Google after you let go. About a second slower than on-device, but the most accurate for বাংলা."
        case .cloud: "Groq (whisper-large-v3-turbo) is the fastest; OpenAI's gpt-4o-transcribe is strong for বাংলা."
        }
    }
}

// MARK: Building blocks

/// Large serif page heading used across the main window.
struct PageTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Brand.display(32)).foregroundStyle(Brand.ink)
            if let subtitle {
                Text(subtitle).font(Brand.display(15, italic: true)).foregroundStyle(Brand.muted)
            }
        }
    }
}

/// A rounded card with an icon header; rows inside are separated by hairlines.
struct SettingsCard<Content: View>: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Brand.onLavender)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Brand.lavender))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Brand.ink)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle).font(.system(size: 12)).foregroundStyle(Brand.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                content
            }
            .padding(.leading, 44)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Brand.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Brand.line))
    }
}

/// One setting: label (and optional hint) on the left, control on the right.
struct SettingRow<Control: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Brand.ink)
                if let detail {
                    Text(detail).font(.system(size: 11)).foregroundStyle(Brand.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control
        }
    }
}

/// Shows the current shortcut and records a new one.
private struct ShortcutRecorder: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        SettingRow(title: "Push-to-talk shortcut",
                   detail: "One key, a combo like ⌃⌥Space, or several modifiers like ⌃⌥") {
            HStack(spacing: 8) {
                if state.isRecordingHotkey {
                    Text("Press keys… Esc cancels")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Brand.coral)
                    Button("Cancel") { state.cancelHotkeyRecording() }
                        .buttonStyle(OutlineButtonStyle())
                } else {
                    Keycap(text: state.hotkey.label)
                    Button("Record New") { state.recordHotkey() }
                        .buttonStyle(LavenderButtonStyle())
                        .disabled(!state.hotkeyActive)
                }
            }
        }
        if state.hotkey == .fn && state.globeKeyAction != 0 {
            Text("Your 🌐 key also has a system action. Set Keyboard → “Press 🌐 key to” → Do Nothing.")
                .font(.system(size: 11.5))
                .foregroundStyle(Brand.coral)
        }
        if !state.hotkeyActive {
            Text("Turn on Accessibility for Echo (Setup) to use or record a shortcut.")
                .font(.system(size: 11.5))
                .foregroundStyle(Brand.muted)
        }
    }
}

/// Download and status for the Parakeet engine.
private struct ParakeetSection: View {
    @ObservedObject var parakeet: Parakeet
    let englishOnly: Bool

    var body: some View {
        if englishOnly {
            Text("Parakeet only understands English. Set Language to English only to use it; other languages keep using On-device.")
                .font(.system(size: 11.5))
                .foregroundStyle(Brand.coral)
        }
        SettingRow(title: "Model", detail: "Parakeet Unified English 0.6B, about 0.7 GB") {
            HStack(spacing: 8) {
                switch parakeet.status {
                case .notDownloaded:
                    Text("Not downloaded").foregroundStyle(Brand.muted)
                    Button("Download") { parakeet.prepare() }.buttonStyle(LavenderButtonStyle())
                case .downloading(let fraction):
                    ProgressView(value: fraction).frame(width: 140)
                    Text("\(Int(fraction * 100))%").monospacedDigit().foregroundStyle(Brand.muted)
                case .downloaded:
                    Text("Downloaded").foregroundStyle(Brand.muted)
                    Button("Load Now") { parakeet.prepare() }.buttonStyle(OutlineButtonStyle())
                case .loading:
                    ProgressView().controlSize(.small)
                    Text("Preparing for your Mac…").foregroundStyle(Brand.muted)
                case .ready:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Brand.teal)
                    Text("Ready").foregroundStyle(Brand.ink)
                    Button("Delete") { parakeet.deleteModel() }.buttonStyle(OutlineButtonStyle())
                case .failed(let message):
                    Text(message).foregroundStyle(Brand.coral).lineLimit(2)
                    Button("Retry") { parakeet.prepare() }.buttonStyle(OutlineButtonStyle())
                }
            }
            .font(.system(size: 12))
        }
    }
}

/// Model choice, download progress and status for the Local Whisper engine.
private struct WhisperModelSection: View {
    @ObservedObject var whisper: LocalWhisper

    var body: some View {
        SettingRow(title: "Whisper model") {
            Picker("", selection: $whisper.model) {
                ForEach(WhisperModel.allCases) { Text($0.label).tag($0) }
            }
            .labelsHidden()
            .frame(width: 280)
            .disabled(isBusy)
        }

        SettingRow(title: "Status") {
            HStack(spacing: 8) {
                switch whisper.status {
                case .notDownloaded:
                    Text("Not downloaded").foregroundStyle(Brand.muted)
                    Button("Download") { whisper.download() }.buttonStyle(LavenderButtonStyle())
                case .downloading(let fraction):
                    ProgressView(value: fraction).frame(width: 140)
                    Text("\(Int(fraction * 100))%").monospacedDigit().foregroundStyle(Brand.muted)
                case .downloaded:
                    Text("Downloaded").foregroundStyle(Brand.muted)
                    Button("Load Now") { whisper.load() }.buttonStyle(OutlineButtonStyle())
                case .loading:
                    ProgressView().controlSize(.small)
                    Text("Preparing for your Mac…").foregroundStyle(Brand.muted)
                case .ready:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Brand.teal)
                    Text("Ready").foregroundStyle(Brand.ink)
                case .failed(let message):
                    Text(message).foregroundStyle(Brand.coral).lineLimit(2)
                    Button("Retry") {
                        if whisper.isDownloaded { whisper.load() } else { whisper.download() }
                    }
                    .buttonStyle(OutlineButtonStyle())
                }
            }
            .font(.system(size: 12))
        }

        if whisper.status == .loading {
            Text("The first load optimizes the model for your Mac's Neural Engine and can take a few minutes. After that it loads in seconds.")
                .font(.system(size: 11.5)).foregroundStyle(Brand.muted)
        }

        SettingRow(title: whisper.customFolder == nil ? "Already have a model?" : "Using folder",
                   detail: whisper.customFolder?.lastPathComponent) {
            HStack(spacing: 8) {
                Button("Choose Folder…") { whisper.chooseFolder() }.buttonStyle(OutlineButtonStyle())
                if whisper.isDownloaded {
                    Button("Show") { whisper.revealInFinder() }.buttonStyle(OutlineButtonStyle())
                    Button(whisper.customFolder == nil ? "Delete" : "Stop Using") { whisper.deleteDownloadedModel() }
                        .buttonStyle(OutlineButtonStyle())
                }
            }
            .disabled(isBusy)
        }
    }

    private var isBusy: Bool {
        if case .downloading = whisper.status { return true }
        return whisper.status == .loading
    }
}

/// Settings-field mirror of the saved keys. (A plain ObservableObject rather than @State,
/// because SwiftUI's macro plugins only ship with full Xcode, not the Command Line Tools.)
final class APIKeys: ObservableObject {
    /// One shared store, so Settings, the setup window and dictation always agree on the key.
    static let shared = APIKeys()

    @Published var cloudSTT = SecretStore.get(.cloudSTT) ?? "" {
        didSet { scheduleCommit() }
    }
    @Published var anthropic = SecretStore.get(.anthropic) ?? "" {
        didSet { scheduleCommit() }
    }
    @Published var gemini = SecretStore.get(.gemini) ?? "" {
        didSet { scheduleCommit() }
    }
    @Published var elevenlabs = SecretStore.get(.elevenlabs) ?? "" {
        didSet { scheduleCommit() }
    }
    @Published var workspaceID = UserDefaults.standard.string(forKey: "anthropicWorkspaceID") ?? "" {
        didSet { scheduleCommit() }
    }

    /// Whether the saved Claude key actually works, shown next to the field.
    @Published private(set) var anthropicCheck: KeyCheck = .none

    private var commitTask: Task<Void, Never>?
    private var savedAnthropic = SecretStore.get(.anthropic) ?? ""
    private var savedWorkspace = UserDefaults.standard.string(forKey: "anthropicWorkspaceID") ?? ""

    private init() {
        Task { @MainActor in await self.verify() }
    }

    /// Fields save and re-check once, after typing stops, never on every keystroke.
    private func scheduleCommit() {
        commitTask?.cancel()
        commitTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard let self, !Task.isCancelled else { return }
            await self.commit()
        }
    }

    @MainActor
    private func commit() async {
        SecretStore.set(cloudSTT, for: .cloudSTT)
        SecretStore.set(gemini, for: .gemini)
        SecretStore.set(elevenlabs, for: .elevenlabs)

        let key = SecretStore.clean(anthropic)
        let workspace = workspaceID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key != savedAnthropic || workspace != savedWorkspace else { return }

        // Only text that looks like a real key replaces the saved one, so a stray paste can't
        // overwrite a working key.
        if !key.isEmpty, let problem = AnthropicPolisher.formatProblem(key) {
            anthropicCheck = .failed(problem + ". Your previous key is still saved")
            return
        }

        let wasEmpty = savedAnthropic.isEmpty
        UserDefaults.standard.set(workspace, forKey: "anthropicWorkspaceID")
        savedWorkspace = workspace
        guard SecretStore.set(key, for: .anthropic) || key.isEmpty else {
            anthropicCheck = .failed("Couldn't save the key. Quit Echo, reopen, and paste it again")
            return
        }
        savedAnthropic = key
        // Adding a key is a clear sign the user wants AI cleanup.
        if wasEmpty && !key.isEmpty { AppState.shared.polishEnabled = true }
        await verify()
    }

    /// Checks the key as saved, i.e. exactly what dictation will send.
    @MainActor
    func verify() async {
        AppState.shared.refreshKeys()
        guard let key = SecretStore.get(.anthropic) else {
            anthropicCheck = .none
            AppState.shared.claudeKeyCheck = .none
            return
        }
        anthropicCheck = .checking
        let result = await AnthropicPolisher.verify(apiKey: key)
        guard SecretStore.get(.anthropic) == key else { return } // the key changed meanwhile
        anthropicCheck = result
        AppState.shared.claudeKeyCheck = result
    }
}

/// One line under a key field: checking / works / what's wrong.
struct KeyStatusLine: View {
    let check: KeyCheck

    var body: some View {
        switch check {
        case .none:
            EmptyView()
        case .checking:
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Checking key…")
            }
            .font(.caption).foregroundStyle(.secondary)
        case .valid:
            Label("Key works", systemImage: "checkmark.circle.fill")
                .font(.caption).foregroundStyle(Brand.teal)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.circle.fill")
                .font(.caption).foregroundStyle(Brand.coral)
        }
    }
}
