import AppKit
import SwiftUI

/// Every model in one place, like Wispr Blow's model list: what turns your voice into text, and
/// what cleans it up. Click a row to use it; download, delete and keys live on the row.
struct ModelsPage: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var keys = APIKeys.shared
    @ObservedObject private var parakeet = Parakeet.shared
    @ObservedObject private var local = LocalCleanup.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            PageTitle(title: "Models", subtitle: "Choose what turns your voice into text, and what cleans it up.")

            SettingsGroup(title: "Speech · turns your voice into text", footer: speechFooter) {
                speechRow(.apple, name: "On-device", tags: [("Built in", Brand.goldText), ("Offline", Brand.muted)],
                          note: "Apple's model. Live words as you talk; ready the moment you let go. Bengali comes out as Banglish.") {
                    Text("Ready").font(.system(size: 12)).foregroundStyle(Brand.muted)
                }
                RowDivider()
                speechRow(.parakeet, name: "Parakeet", tags: [("English", Brand.muted), ("Offline", Brand.muted)],
                          note: "NVIDIA Parakeet Unified 0.6B on the Neural Engine. About 50 ms after you let go. 0.7 GB.") {
                    ParakeetStatus(parakeet: parakeet)
                }
                RowDivider()
                speechRow(.groq, name: "Groq Whisper", tags: [("Free tier", Brand.goldText), ("Cloud", Brand.muted)],
                          note: "OpenAI's full Whisper Large v3 on Groq's servers. Fast, about 100 languages. Compare its বাংলা with Gemini.") {
                    KeyBadge(hasKey: !keys.groq.isEmpty)
                }
                if state.engine == .groq {
                    SettingRow(title: "Whisper model") {
                        Picker("", selection: $state.groqModel) {
                            ForEach(AIModels.groq, id: \.id) { Text($0.label).tag($0.id) }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                    }
                    .padding(.leading, 30)
                }
                RowDivider()
                speechRow(.elevenlabs, name: "ElevenLabs Scribe", tags: [("বাংলা", Brand.goldText), ("Cloud", Brand.muted)],
                          note: "Most accurate Bengali in published tests. Writes বাংলা directly. Paid per minute.") {
                    KeyBadge(hasKey: !keys.elevenlabs.isEmpty)
                }
                RowDivider()
                speechRow(.gemini, name: "Gemini", tags: [("বাংলা", Brand.goldText), ("Cloud", Brand.muted)],
                          note: "Hears and cleans in one pass. About a second slower than on-device.") {
                    KeyBadge(hasKey: !keys.gemini.isEmpty)
                }
                if state.engine == .gemini {
                    SettingRow(title: "Gemini model") {
                        Picker("", selection: $state.geminiModel) {
                            ForEach(AIModels.gemini, id: \.id) { Text($0.label).tag($0.id) }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                    }
                    .padding(.leading, 30)
                }
            }

            SettingsGroup(title: "Cleanup · cleans up what you said", footer: cleanupFooter) {
                cleanupRow(.claude, name: "Claude", tags: [("বাংলা", Brand.goldText), ("Cloud", Brand.muted)],
                           note: "Careful cleanup and the most reliable বাংলা spelling.") {
                    KeyBadge(hasKey: !keys.anthropic.isEmpty)
                }
                if state.cleanupEngine == .claude {
                    SettingRow(title: "Claude model") {
                        Picker("", selection: $state.polishModel) {
                            ForEach(AIModels.claude, id: \.id) { Text($0.label).tag($0.id) }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                    }
                    .padding(.leading, 30)
                }
                RowDivider()
                cleanupRow(.gemini, name: "Gemini", tags: [("বাংলা", Brand.goldText), ("Free tier", Brand.goldText), ("Cloud", Brand.muted)],
                           note: "Cleans with your Gemini key. With Gemini as the speech engine too, it all happens in one step.") {
                    KeyBadge(hasKey: !keys.gemini.isEmpty)
                }
                if state.cleanupEngine == .gemini {
                    SettingRow(title: "Gemini cleanup model") {
                        Picker("", selection: $state.geminiCleanupModel) {
                            ForEach(AIModels.gemini, id: \.id) { Text($0.label).tag($0.id) }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                    }
                    .padding(.leading, 30)
                }
                RowDivider()
                cleanupRow(.local, name: "On this Mac", tags: [("Free", Brand.goldText), ("Offline", Brand.muted)],
                           note: "A small Qwen model via llama.cpp. Private, no key. Best for English and Banglish.") {
                    if case .failed(let message) = local.server {
                        Text(message).font(.system(size: 11.5)).foregroundStyle(Brand.coral)
                    } else if state.cleanupEngine == .local && local.server == .starting {
                        HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Starting…") }
                            .font(.system(size: 12)).foregroundStyle(Brand.muted)
                    } else if state.cleanupEngine == .local && local.server == .ready {
                        Text("Running").font(.system(size: 12)).foregroundStyle(Brand.ready)
                    }
                }
                if state.cleanupEngine == .local {
                    if LocalCleanup.serverBinary == nil {
                        LlamaMissing().padding(.leading, 30).padding(.bottom, 12)
                    }
                    ForEach(CleanupModel.all) { model in
                        LocalModelRow(model: model, local: local)
                            .padding(.leading, 30)
                    }
                }
            }
        }
        .frame(maxWidth: 720, alignment: .leading)
    }

    private var speechFooter: String {
        if state.engine == .parakeet && state.language != .english {
            return "Parakeet only understands English. With your language set to \(state.language.shortLabel), NotypeX uses On-device."
        }
        if state.engine.writesBengaliScript && state.language == .banglish {
            return state.hasAIKey ? "This engine writes Bengali script, so Claude or Gemini turns it into Banglish."
                : "This engine writes Bengali script. Add a Claude or Gemini key to get Banglish; until then NotypeX uses On-device."
        }
        return "Add API keys in Settings → API keys."
    }

    private var cleanupFooter: String {
        state.polishEnabled ? "Cleanup removes fillers, stutters and spoken corrections, then applies your style."
            : "Cleanup is off. Turn it on in Settings → Cleanup."
    }

    private func speechRow<Status: View>(_ kind: EngineKind, name: String, tags: [(String, Color)], note: String,
                                         @ViewBuilder status: () -> Status) -> some View {
        ModelRow(selected: state.engine == kind, name: name, tags: tags, note: note, status: status()) {
            state.engine = kind
            if kind == .parakeet && !parakeet.isDownloaded { parakeet.prepare() }
        }
    }

    private func cleanupRow<Status: View>(_ kind: CleanupEngine, name: String, tags: [(String, Color)], note: String,
                                          @ViewBuilder status: () -> Status) -> some View {
        ModelRow(selected: state.cleanupEngine == kind, name: name, tags: tags, note: note, status: status()) {
            state.cleanupEngine = kind
        }
    }
}

/// A selectable model: radio dot, name, tags, one-line note, status on the right.
private struct ModelRow<Status: View>: View {
    let selected: Bool
    let name: String
    let tags: [(String, Color)]
    let note: String
    let status: Status
    let select: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Button(action: select) {
                HStack(alignment: .top, spacing: 12) {
                    RadioDot(on: selected).padding(.top, 2)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(name).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Brand.ink)
                            ForEach(tags, id: \.0) { Tag(text: $0.0, tint: $0.1) }
                        }
                        Text(note).font(.system(size: 11.5)).foregroundStyle(Brand.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            status
        }
        .padding(.vertical, 12)
    }
}

private struct RadioDot: View {
    let on: Bool

    var body: some View {
        ZStack {
            Circle().strokeBorder(on ? Brand.gold : Brand.ink.opacity(0.25), lineWidth: 1.5)
            if on { Circle().fill(Brand.gold).padding(4) }
        }
        .frame(width: 16, height: 16)
        .animation(.easeOut(duration: 0.15), value: on)
    }
}

private struct KeyBadge: View {
    let hasKey: Bool

    var body: some View {
        if hasKey {
            Text("Key added").font(.system(size: 12)).foregroundStyle(Brand.muted)
        } else {
            Button("Add key") { MainNav.shared.page = .settings }
                .buttonStyle(OutlineButtonStyle())
        }
    }
}

private struct ParakeetStatus: View {
    @ObservedObject var parakeet: Parakeet

    var body: some View {
        HStack(spacing: 8) {
            switch parakeet.status {
            case .notDownloaded:
                Button("Download") { parakeet.prepare() }.buttonStyle(OutlineButtonStyle())
            case .downloading(let fraction):
                ProgressView(value: fraction).frame(width: 90)
                Text("\(Int(fraction * 100))%").monospacedDigit().foregroundStyle(Brand.muted)
            case .downloaded:
                Text("Downloaded").foregroundStyle(Brand.muted)
            case .loading:
                ProgressView().controlSize(.small)
                Text("Preparing…").foregroundStyle(Brand.muted)
            case .ready:
                Text("Ready").foregroundStyle(Brand.muted)
                Button { parakeet.deleteModel() } label: { Image(systemName: "trash") }
                    .buttonStyle(.plain).foregroundStyle(Brand.muted).help("Delete model")
            case .failed(let message):
                Text(message).foregroundStyle(Brand.coral).lineLimit(1).frame(maxWidth: 140)
                Button("Retry") { parakeet.prepare() }.buttonStyle(OutlineButtonStyle())
            }
        }
        .font(.system(size: 12))
    }
}

/// One downloadable Qwen cleanup model under "On this Mac".
private struct LocalModelRow: View {
    let model: CleanupModel
    @ObservedObject var local: LocalCleanup

    var body: some View {
        let selected = local.selected == model.id
        HStack(spacing: 12) {
            Button { local.selected = model.id; if local.isDownloaded(model) { local.prepare() } } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? Brand.gold : Brand.ink.opacity(0.25))
                        .font(.system(size: 13))
                        .padding(.top, 1)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(model.name).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Brand.ink)
                            Text(model.sizeLabel).font(.system(size: 11)).foregroundStyle(Brand.muted)
                        }
                        Text(model.note).font(.system(size: 11)).foregroundStyle(Brand.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                switch local.files[model.id] ?? .notDownloaded {
                case .notDownloaded:
                    Button("Download") { local.selected = model.id; local.download(model) }
                        .buttonStyle(OutlineButtonStyle())
                case .downloading(let fraction):
                    ProgressView(value: fraction).frame(width: 90)
                    Text("\(Int(fraction * 100))%").monospacedDigit().foregroundStyle(Brand.muted)
                    Button { local.cancelDownload(model) } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(Brand.muted).help("Cancel")
                case .verifying:
                    ProgressView().controlSize(.small)
                    Text("Checking…").foregroundStyle(Brand.muted)
                case .downloaded:
                    Button { local.delete(model) } label: { Image(systemName: "trash") }
                        .buttonStyle(.plain).foregroundStyle(Brand.muted).help("Delete model")
                case .failed(let message):
                    Text(message).foregroundStyle(Brand.coral).lineLimit(1).frame(maxWidth: 150)
                    Button("Retry") { local.download(model) }.buttonStyle(OutlineButtonStyle())
                }
            }
            .font(.system(size: 12))
        }
        .padding(.vertical, 8)
    }
}

/// Shown when llama.cpp isn't installed.
private struct LlamaMissing: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Brand.coral)
            Text("Needs llama.cpp. In Terminal run")
                .font(.system(size: 12)).foregroundStyle(Brand.ink)
            Text("brew install llama.cpp")
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5).fill(Brand.line))
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("brew install llama.cpp", forType: .string)
            }
            .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Brand.muted)
        }
    }
}
