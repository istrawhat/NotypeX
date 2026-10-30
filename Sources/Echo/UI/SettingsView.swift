import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var keys = APIKeys.shared

    var body: some View {
        TabView {
            GeneralTab()
                .tabItem { Label("General", systemImage: "gearshape") }
            DictationTab(keys: keys)
                .tabItem { Label("Dictation", systemImage: "waveform") }
            AITab(keys: keys)
                .tabItem { Label("AI Cleanup", systemImage: "sparkles") }
        }
        .frame(width: 540)
        .environmentObject(state)
    }
}

private struct GeneralTab: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Echo")
                            .font(Brand.display(26))
                        Text("Don't type, just speak.")
                            .font(Brand.display(14, italic: true))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }

            Section {
                ShortcutRecorder()
            } header: {
                Text("Push to talk")
            } footer: {
                Text("Hold the shortcut while you speak; let go to paste. Pick a single modifier (like Right ⌥) or record any combination.")
            }

            Section("General") {
                Picker("Appearance", selection: $state.appearance) {
                    ForEach(AppearanceMode.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Launch Echo at login", isOn: $state.launchAtLogin)
                Toggle("Play start and stop sounds", isOn: $state.soundsEnabled)
            }
        }
        .formStyle(.grouped)
        .frame(height: 430)
    }
}

/// Shows the current shortcut and lets the user pick a preset or record a new one.
private struct ShortcutRecorder: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        LabeledContent("Shortcut") {
            HStack(spacing: 8) {
                if state.isRecordingHotkey {
                    Text("Press keys… (Esc to cancel)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Brand.coral)
                    Button("Cancel") { state.cancelHotkeyRecording() }
                } else {
                    Keycap(text: state.hotkey.label)
                    Button("Record New…") { state.recordHotkey() }
                        .disabled(!state.hotkeyActive)
                }
            }
        }
        LabeledContent("Presets") {
            HStack(spacing: 6) {
                ForEach(Hotkey.presets, id: \.keyCode) { preset in
                    Button(preset.label) { state.hotkey = preset }
                        .disabled(state.hotkey == preset)
                }
            }
        }
        if state.hotkey == .fn && state.globeKeyAction != 0 {
            Text("Your 🌐 key also has a system action. Set Keyboard → “Press 🌐 key to” → Do Nothing.")
                .font(.caption)
                .foregroundStyle(Brand.coral)
        }
        if !state.hotkeyActive {
            Text("Turn on Accessibility for Echo to use or record a shortcut.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct DictationTab: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var keys: APIKeys

    var body: some View {
        Form {
            Section {
                Picker("Language", selection: $state.language) {
                    ForEach(DictationLanguage.allCases) { Text($0.label).tag($0) }
                }
            } footer: {
                Text(languageNote)
            }

            Section {
                Picker("Engine", selection: $state.engine) {
                    ForEach(EngineKind.allCases) { Text($0.label).tag($0) }
                }
                switch state.engine {
                case .apple:
                    EmptyView()
                case .whisperLocal:
                    WhisperModelSection(whisper: LocalWhisper.shared)
                case .gemini:
                    SecureField("Gemini API key", text: $keys.gemini)
                    Picker("Model", selection: $state.geminiModel) {
                        ForEach(AIModels.gemini, id: \.id) { Text($0.label).tag($0.id) }
                    }
                case .cloud:
                    TextField("Base URL", text: $state.cloudBaseURL)
                    TextField("Model", text: $state.cloudModel)
                    SecureField("API key", text: $keys.cloudSTT)
                }
            } header: {
                Text("Speech recognition")
            } footer: {
                Text(engineNote)
            }
        }
        .formStyle(.grouped)
        .frame(height: 430)
    }

    private var languageNote: String {
        switch state.language {
        case .banglaScript:
            let auto = "Speak Bengali, English or both: English stays English, Bengali is written in বাংলা. "
            if state.engine == .gemini { return auto + "Gemini writes it directly." }
            return auto + (keys.anthropicCheck == .valid
                ? "Claude fixes spelling and যুক্তাক্ষর."
                : "Without a working AI key the spelling is approximate. Add one in AI Cleanup for accurate যুক্তাক্ষর.")
        case .banglish:
            return "Speak Bengali, English or both. Bengali is written in English letters, e.g. “amar sonar bangla”."
        case .english, .system:
            return ""
        }
    }

    private var engineNote: String {
        switch state.engine {
        case .apple: "Transcribes while you talk, so text is ready the moment you let go. Works offline."
        case .whisperLocal: state.language == .english
            ? "Runs OpenAI's Whisper on your Mac's Neural Engine: offline and private. It starts after you let go, so it's slower than On-device."
            : "Not recommended for বাংলা: in tests on this Mac, Whisper's Bengali was garbled and took 7–40 s per sentence. On-device (plus Claude for spelling) was faster and far more accurate. Banglish always uses On-device."
        case .gemini: "Sends audio to Google after you let go. Slower than on-device (about a second) but the most accurate for বাংলা, and cleanup happens in the same request."
        case .cloud: "Groq (whisper-large-v3-turbo) is the fastest; OpenAI's gpt-4o-transcribe is strong for বাংলা."
        }
    }
}

/// Model choice, download progress and status for the Local Whisper engine.
private struct WhisperModelSection: View {
    @ObservedObject var whisper: LocalWhisper

    var body: some View {
        Picker("Model", selection: $whisper.model) {
            ForEach(WhisperModel.allCases) { Text($0.label).tag($0) }
        }
        .disabled(isBusy)

        LabeledContent("Status") {
            HStack(spacing: 8) {
                switch whisper.status {
                case .notDownloaded:
                    Text("Not downloaded").foregroundStyle(.secondary)
                    Button("Download") { whisper.download() }
                case .downloading(let fraction):
                    ProgressView(value: fraction).frame(width: 140)
                    Text("\(Int(fraction * 100))%").monospacedDigit().foregroundStyle(.secondary)
                case .downloaded:
                    Text("Downloaded").foregroundStyle(.secondary)
                    Button("Load Now") { whisper.load() }
                case .loading:
                    ProgressView().controlSize(.small)
                    Text("Preparing for your Mac…").foregroundStyle(.secondary)
                case .ready:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Brand.teal)
                    Text("Ready")
                case .failed(let message):
                    Text(message).foregroundStyle(Brand.coral).lineLimit(2)
                    Button("Retry") {
                        if whisper.isDownloaded { whisper.load() } else { whisper.download() }
                    }
                }
            }
        }

        if whisper.status == .loading {
            Text("The first load optimizes the model for your Mac's Neural Engine and can take a few minutes. After that it loads in seconds.")
                .font(.caption).foregroundStyle(.secondary)
        }

        LabeledContent(whisper.customFolder == nil ? "Already have a model?" : "Using folder") {
            HStack(spacing: 8) {
                if let folder = whisper.customFolder {
                    Text(folder.lastPathComponent).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                }
                Button("Choose Folder…") { whisper.chooseFolder() }
                if whisper.isDownloaded {
                    Button("Show in Finder") { whisper.revealInFinder() }
                    Button(whisper.customFolder == nil ? "Delete" : "Stop Using") { whisper.deleteDownloadedModel() }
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

private struct AITab: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var keys: APIKeys

    var body: some View {
        Form {
            Section {
                Toggle("AI cleanup (remove fillers, fix punctuation, apply corrections)", isOn: $state.polishEnabled)
            } header: {
                Text("AI cleanup")
            } footer: {
                Text(keys.anthropic.isEmpty
                     ? "No key yet: cleanup runs offline (removes um/uh, capitals, final punctuation). Add your Claude key below for the full edit and accurate বাংলা spelling."
                     : "Claude also fixes বাংলা spelling and যুক্তাক্ষর for the on-device engine.")
            }

            Section("Claude") {
                SecureField("Anthropic API key", text: $keys.anthropic)
                TextField("Workspace ID (only if asked)", text: $keys.workspaceID, prompt: Text("wrkspc_…"))
                KeyStatusLine(check: keys.anthropicCheck)
                Picker("Model", selection: $state.polishModel) {
                    ForEach(AIModels.claude, id: \.id) { Text($0.label).tag($0.id) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(height: 430)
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
