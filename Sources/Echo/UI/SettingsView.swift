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
        .background(Brand.canvas)
    }
}

/// Settings: shortcut, language, cleanup and style, keys, general. Models have their own page.
struct SettingsPage: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var keys = APIKeys.shared
    @ObservedObject private var local = LocalCleanup.shared
    @ObservedObject private var nav = MainNav.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            PageTitle(title: "Settings", subtitle: "How NotypeX listens and writes.")

            SettingsGroup(title: "Shortcut", footer: "Esc cancels a recording at any time.") {
                ShortcutRecorder()
                RowDivider()
                SettingRow(title: "Mode") {
                    Picker("", selection: $state.shortcutMode) {
                        ForEach(ShortcutMode.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 280)
                }
                if state.shortcutMode == .hold {
                    RowDivider()
                    SettingRow(title: "Hands-free lock", detail: state.hotkey.modifierOnly ? "Double-tap, or press Space while holding" : "Double-tap to keep recording") {
                        EchoToggle(isOn: $state.doubleTapLock)
                    }
                }
                RowDivider()
                SettingRow(title: "Paste last dictation", detail: "Types your previous dictation again") {
                    HStack(spacing: 10) {
                        Keycap(text: "⌥⇧V")
                        EchoToggle(isOn: $state.pasteLastEnabled)
                    }
                }
            }

            SettingsGroup(title: "Language", footer: languageNote) {
                SettingRow(title: "Dictation language") {
                    Picker("", selection: $state.language) {
                        ForEach(DictationLanguage.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 220)
                }
            }

            SettingsGroup(title: "Cleanup", footer: cleanupNote) {
                SettingRow(title: "Clean up dictation", detail: "Fillers, stutters, “no wait…” corrections") {
                    EchoToggle(isOn: $state.polishEnabled)
                }
                RowDivider()
                SettingRow(title: "Cleaned by") {
                    Picker("", selection: $state.cleanupEngine) {
                        ForEach(CleanupEngine.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 280)
                }
                RowDivider()
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Style").font(.system(size: 13, weight: .medium)).foregroundStyle(Brand.ink)
                        Spacer()
                        Picker("", selection: $state.writingStyle) {
                            ForEach(WritingStyle.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 360)
                    }
                    Text(state.writingStyle.example)
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.vertical, 11)
            }

            SettingsGroup(title: "Editing and pasting", footer: "Password fields and terminals are never read, and NotypeX never takes screenshots.") {
                SettingRow(title: "Edit selected text", detail: "Select text, hold the shortcut and say “make this shorter”") {
                    EchoToggle(isOn: $state.editMode)
                }
                RowDivider()
                SettingRow(title: "Use nearby text for spelling",
                           detail: "Sends up to 400 characters around your cursor to the service that writes or cleans your dictation") {
                    EchoToggle(isOn: $state.useNearbyText)
                }
                RowDivider()
                SettingRow(title: "Paste where I started", detail: "Returns to that field, even if you switched windows") {
                    EchoToggle(isOn: $state.pasteWhereStarted)
                }
            }

            SettingsGroup(title: "API keys", footer: "Keys stay in a private file on this Mac. NotypeX sends audio or text only to the service you choose.") {
                SettingRow(title: "Claude", detail: "Cleanup and বাংলা spelling · console.anthropic.com") {
                    VStack(alignment: .trailing, spacing: 4) {
                        SecureField("sk-ant-api…", text: $keys.anthropic).textFieldStyle(.roundedBorder).frame(width: 260)
                        KeyStatusLine(check: keys.anthropicCheck)
                    }
                }
                RowDivider()
                SettingRow(title: "Groq", detail: "Whisper speech engine, free tier · console.groq.com") {
                    SecureField("gsk_…", text: $keys.groq).textFieldStyle(.roundedBorder).frame(width: 260)
                }
                RowDivider()
                SettingRow(title: "ElevenLabs", detail: "Scribe speech engine · elevenlabs.io") {
                    SecureField("", text: $keys.elevenlabs).textFieldStyle(.roundedBorder).frame(width: 260)
                }
                RowDivider()
                SettingRow(title: "Gemini", detail: "Speech engine and cleanup · aistudio.google.com") {
                    SecureField("", text: $keys.gemini).textFieldStyle(.roundedBorder).frame(width: 260)
                }
                RowDivider()
                DisclosureGroup(isExpanded: $nav.showAdvanced) {
                    SettingRow(title: "Claude workspace ID", detail: "Only if Anthropic asks for it") {
                        TextField("wrkspc_…", text: $keys.workspaceID).textFieldStyle(.roundedBorder).frame(width: 260)
                    }
                } label: {
                    Text("Advanced").font(.system(size: 12, weight: .medium)).foregroundStyle(Brand.muted)
                }
                .padding(.vertical, 10)
            }

            SettingsGroup(title: "General") {
                SettingRow(title: "Appearance") {
                    Picker("", selection: $state.appearance) {
                        ForEach(AppearanceMode.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 220)
                }
                RowDivider()
                SettingRow(title: "Launch at login") { EchoToggle(isOn: $state.launchAtLogin) }
                RowDivider()
                SettingRow(title: "Start and stop sounds") { EchoToggle(isOn: $state.soundsEnabled) }
                RowDivider()
                SettingRow(title: "Keep history") {
                    Picker("", selection: $state.historyRetention) {
                        ForEach(HistoryRetention.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 140)
                }
                RowDivider()
                SettingRow(title: "Permissions", detail: "Microphone and Accessibility") {
                    Button("Open Setup") { OnboardingController.shared.show() }
                        .buttonStyle(OutlineButtonStyle())
                }
            }
        }
        .frame(maxWidth: 680, alignment: .leading)
    }

    private var languageNote: String {
        switch state.language {
        case .banglaScript:
            "Speak Bengali, English or both: English stays English, Bengali is written in বাংলা."
        case .banglish:
            "Speak Bengali, English or both. Bengali is written in English letters, e.g. “amar sonar bangla”."
        case .english, .system:
            "NotypeX writes exactly what you say."
        }
    }

    private var cleanupNote: String {
        switch state.cleanupEngine {
        case .claude:
            return keys.anthropic.isEmpty
                ? "Add a Claude key below for full cleanup. Without one, a basic offline pass removes hesitation sounds and stutters."
                : "Claude cleans up and spells বাংলা correctly. Text is sent to Anthropic."
        case .gemini:
            if keys.gemini.isEmpty { return "Add a Gemini key below to clean up with Gemini." }
            return state.engine == .gemini
                ? "Gemini hears and cleans in one step, so there's no extra wait. Text and audio are sent to Google."
                : "Gemini cleans up and spells বাংলা correctly. Text is sent to Google."
        case .local:
            if LocalCleanup.serverBinary == nil {
                return "Cleanup on this Mac needs llama.cpp. Install it with: brew install llama.cpp"
            }
            if !local.isDownloaded(local.selectedModel) {
                return "Download a cleanup model in Models. Until then NotypeX uses your cloud key or the basic pass."
            }
            return "\(local.selectedModel.name) cleans up on this Mac: free and private. বাংলা still goes to Claude or Gemini when you have a key, because small models spell it poorly."
        }
    }
}

/// Shows the current shortcut and records a new one.
private struct ShortcutRecorder: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        SettingRow(title: "Push-to-talk shortcut", detail: "One key, a combo like ⌃⌥Space, or modifiers like ⌃⌥") {
            HStack(spacing: 8) {
                if state.isRecordingHotkey {
                    Text("Press keys… Esc cancels")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Brand.coral)
                    Button("Cancel") { state.cancelHotkeyRecording() }
                        .buttonStyle(OutlineButtonStyle())
                } else {
                    Keycap(text: state.hotkey.label)
                    Button("Change") { state.recordHotkey() }
                        .buttonStyle(OutlineButtonStyle())
                        .disabled(!state.hotkeyActive)
                }
            }
        }
        if state.hotkey == .fn && state.globeKeyAction != 0 {
            Text("Your 🌐 key also has a system action. Set Keyboard → “Press 🌐 key to” → Do Nothing.")
                .font(.system(size: 11.5))
                .foregroundStyle(Brand.coral)
                .padding(.bottom, 10)
        }
        if !state.hotkeyActive {
            Text("Turn on Accessibility for NotypeX (Setup) to use or record a shortcut.")
                .font(.system(size: 11.5))
                .foregroundStyle(Brand.muted)
                .padding(.bottom, 10)
        }
    }
}

/// Settings-field mirror of the saved keys. (A plain ObservableObject rather than @State,
/// because SwiftUI's macro plugins only ship with full Xcode, not the Command Line Tools.)
final class APIKeys: ObservableObject {
    /// One shared store, so Settings, the setup window and dictation always agree on the key.
    static let shared = APIKeys()

    @Published var anthropic = SecretStore.get(.anthropic) ?? "" {
        didSet { scheduleCommit() }
    }
    @Published var gemini = SecretStore.get(.gemini) ?? "" {
        didSet { scheduleCommit() }
    }
    @Published var groq = SecretStore.get(.groq) ?? "" {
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
        SecretStore.set(gemini, for: .gemini)
        SecretStore.set(elevenlabs, for: .elevenlabs)
        SecretStore.set(groq, for: .groq)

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
            anthropicCheck = .failed("Couldn't save the key. Quit NotypeX, reopen, and paste it again")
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
                .font(.caption).foregroundStyle(Brand.ready)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.circle.fill")
                .font(.caption).foregroundStyle(Brand.coral)
        }
    }
}
