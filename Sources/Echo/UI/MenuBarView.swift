import SwiftUI

/// The menu bar popover: status, a big talk button, language switch, AI cleanup, recent dictations.
struct MenuBarView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(spacing: 12) {
                if !state.isReady { setupBanner }
                TalkButton()
                LanguageSwitch()
                CleanupToggle()
            }
            .padding(16)

            if !state.history.isEmpty {
                RecentList()
            }

            footer
        }
        .frame(width: 340)
        .background(Brand.cream)
        .environment(\.colorScheme, .light)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 28, height: 28)
            Text("Echo")
                .font(Brand.display(22))
                .foregroundStyle(Brand.ink)
            Spacer()
            StatusChip()
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    private var setupBanner: some View {
        Button {
            OnboardingController.shared.show()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Brand.coral)
                Text("Finish setup to start dictating")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Brand.ink)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Brand.muted)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.coral.opacity(0.1)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Brand.coral.opacity(0.3)))
        }
        .buttonStyle(PressableStyle())
    }

    private var footer: some View {
        HStack(spacing: 4) {
            SettingsLink {
                FooterLabel(icon: "gearshape", text: "Settings")
            }
            .buttonStyle(PressableStyle())
            .simultaneousGesture(TapGesture().onEnded { NSApp.activate() })

            Button { HomeWindowController.shared.show() } label: {
                FooterLabel(icon: "macwindow", text: "Open Echo")
            }
            .buttonStyle(PressableStyle())

            Button { OnboardingController.shared.show() } label: {
                FooterLabel(icon: "checklist", text: "Setup")
            }
            .buttonStyle(PressableStyle())

            Spacer()

            Button { NSApp.terminate(nil) } label: {
                FooterLabel(icon: "power", text: "Quit")
            }
            .buttonStyle(PressableStyle())
            .keyboardShortcut("q")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Brand.surface)
        .overlay(alignment: .top) { Rectangle().fill(Brand.line).frame(height: 1) }
    }
}

struct StatusChip: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        let (text, color): (String, Color) = switch state.phase {
        case .listening: ("Listening", Brand.coral)
        case .transcribing: ("Writing", Brand.ink)
        case .error: ("Error", Brand.coral)
        default: state.isReady ? ("Ready", Brand.teal) : ("Setup needed", Brand.coral)
        }
        HStack(spacing: 6) {
            Circle().fill(color == Brand.teal ? Color(hex: 0x7EE0B5) : color).frame(width: 6, height: 6)
            Text(text).font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(color == Brand.teal ? .white : Brand.ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(color == Brand.teal ? Brand.teal : color.opacity(0.14)))
    }
}

/// Click to start/stop; also shows the hold-to-talk shortcut.
struct TalkButton: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        let listening = state.phase == .listening
        Button { state.toggleDictation() } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(listening ? Brand.coral : Brand.ink)
                        .frame(width: 44, height: 44)
                    Image(systemName: listening ? "stop.fill" : "mic.fill")
                        .font(.system(size: listening ? 15 : 17, weight: .semibold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 4) {
                    if listening {
                        Waveform(levels: state.levels)
                    } else {
                        HStack(spacing: 6) {
                            Text("Hold").foregroundStyle(Brand.muted)
                            Keycap(text: state.hotkey.label)
                            Text("to talk").foregroundStyle(Brand.muted)
                        }
                        .font(.system(size: 13.5, weight: .medium))
                    }
                    Text(listening ? "Click to finish" : "or click here to start")
                        .font(.system(size: 11))
                        .foregroundStyle(Brand.muted.opacity(0.8))
                }
                Spacer()
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Brand.surface))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(listening ? Brand.coral.opacity(0.6) : Brand.line, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }
}

struct LanguageSwitch: View {
    @EnvironmentObject var state: AppState
    private let options: [DictationLanguage] = [.banglaScript, .banglish, .english]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options) { option in
                let selected = state.language == option
                Button { state.language = option } label: {
                    Text(option.shortLabel)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(selected ? Brand.ink : Brand.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background {
                            if selected { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Brand.lavender) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Brand.line.opacity(0.6)))
        .animation(.easeOut(duration: 0.15), value: state.language)
    }
}

struct CleanupToggle: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Brand.ink)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Brand.lavender))
            VStack(alignment: .leading, spacing: 1) {
                Text("AI cleanup")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Brand.ink)
                if case .failed(let problem) = state.claudeKeyCheck {
                    Text(problem)
                        .font(.system(size: 10.5))
                        .foregroundStyle(Brand.coral)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(state.hasAIKey
                         ? "Claude removes fillers, fixes punctuation"
                         : "Add your Claude key in Settings → AI Cleanup")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Brand.muted)
                }
            }
            Spacer()
            Toggle("", isOn: $state.polishEnabled)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
                .tint(Brand.teal)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.surface))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Brand.line))
    }
}

private struct RecentList: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("RECENT")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(Brand.muted)
                Spacer()
                Button("Clear") { state.history.removeAll() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(Brand.muted)
            }
            .padding(.horizontal, 4)

            ForEach(Array(state.history.prefix(5).enumerated()), id: \.offset) { _, text in
                Button { state.copyToClipboard(text) } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Text(text)
                            .font(.system(size: 12.5))
                            .foregroundStyle(Brand.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        Image(systemName: state.justCopied == text ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(state.justCopied == text ? Brand.teal : Brand.muted)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Brand.surface))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .help("Click to copy")
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }
}

struct Keycap: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Brand.ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Brand.ink.opacity(0.15)))
            .shadow(color: Brand.ink.opacity(0.08), radius: 0, y: 1)
    }
}

private struct FooterLabel: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 11, weight: .medium))
            Text(text).font(.system(size: 12, weight: .medium))
        }
        .foregroundStyle(Brand.muted)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .contentShape(Rectangle())
    }
}
