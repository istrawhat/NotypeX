import AppKit
import SwiftUI

/// The setup window: live permission checklist, AI cleanup key, and a place to try the hotkey.
/// Opens automatically on launch until Echo is fully set up, and from the menu any time.
@MainActor
final class OnboardingController {
    static let shared = OnboardingController()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 540, height: 720),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .aqua)
            window.backgroundColor = NSColor(Brand.cream)
            window.contentView = NSHostingView(rootView: OnboardingView().environmentObject(AppState.shared))
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func close() { window?.close() }
}

struct OnboardingView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var keys = APIKeys.shared

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 72, height: 72)
                (Text("Don't type, ").font(Brand.display(32)) + Text("just speak.").font(Brand.display(32, italic: true)))
                    .foregroundStyle(Brand.ink)
                Text("Hold a key, speak বাংলা or English, let go. Your words appear wherever you're typing.")
                    .font(.system(size: 13))
                    .foregroundStyle(Brand.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }

            VStack(spacing: 8) {
                StepRow(
                    number: 1, title: "Microphone",
                    detail: "So Echo can hear you while you hold the key.",
                    done: state.micGranted,
                    action: ("Allow", Permissions.requestMicrophone)
                )
                StepRow(
                    number: 2, title: "Accessibility",
                    detail: "Lets Echo notice the hotkey and type into other apps. Switch Echo on in the list. Already on but not ticked here? Click Reset, then switch it on again.",
                    done: state.accessibilityGranted,
                    action: ("Open Settings", Permissions.requestAccessibility),
                    secondary: ("Reset", Permissions.resetAccessibility)
                )
                if state.hotkey == .fn && state.globeKeyAction != 0 {
                    StepRow(
                        number: 3, title: "🌐 key",
                        detail: "Your 🌐 key also changes input source or opens emoji. Set Keyboard → “Press 🌐 key to” → Do Nothing, or pick another hotkey in Settings.",
                        done: false, warning: true,
                        action: ("Keyboard Settings", Permissions.openKeyboardSettings)
                    )
                }
                AICleanupStep(keys: keys)
            }

            TryItPanel()

            HStack {
                SettingsLink { Text("Settings…") }
                    .buttonStyle(OutlineButtonStyle())
                Spacer()
                Button(state.isReady ? "Done" : "Finish Later") { OnboardingController.shared.close() }
                    .buttonStyle(LavenderButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 32)
        .padding(.top, 34)
        .padding(.bottom, 24)
        .frame(width: 540)
        .background(Brand.cream.ignoresSafeArea())
        .environment(\.colorScheme, .light)
    }
}

private struct StepIcon: View {
    let number: Int
    let done: Bool
    var warning = false

    var body: some View {
        ZStack {
            Circle()
                .fill(done ? Brand.teal : Brand.line)
                .frame(width: 26, height: 26)
            if done {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
            } else if warning {
                Image(systemName: "exclamationmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Brand.coral)
            } else {
                Text("\(number)").font(.system(size: 12, weight: .semibold)).foregroundStyle(Brand.ink)
            }
        }
    }
}

private struct StepRow: View {
    let number: Int
    let title: String
    let detail: String
    let done: Bool
    var warning = false
    let action: (String, () -> Void)
    var secondary: (String, () -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            StepIcon(number: number, done: done, warning: warning)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Brand.ink)
                Text(detail).font(.system(size: 11.5)).foregroundStyle(Brand.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if !done {
                VStack(alignment: .trailing, spacing: 6) {
                    Button(action.0, action: action.1)
                        .buttonStyle(LavenderButtonStyle())
                    if let secondary {
                        Button(secondary.0, action: secondary.1)
                            .buttonStyle(.plain)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Brand.muted)
                            .underline()
                    }
                }
            } else {
                Text("Granted").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Brand.teal)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.surface))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Brand.line))
    }
}

/// Optional step: paste a Claude key to turn on AI cleanup and accurate বাংলা spelling.
private struct AICleanupStep: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var keys: APIKeys

    var body: some View {
        let done = keys.anthropicCheck == .valid && state.polishEnabled
        HStack(alignment: .top, spacing: 14) {
            StepIcon(number: 4, done: done)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("AI cleanup").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Brand.ink)
                    Text("optional").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Brand.muted)
                    Spacer()
                    Toggle("", isOn: $state.polishEnabled)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                        .tint(Brand.teal)
                }
                Text("Claude removes fillers, fixes punctuation, applies your corrections, and spells বাংলা correctly.")
                    .font(.system(size: 11.5)).foregroundStyle(Brand.muted)
                    .fixedSize(horizontal: false, vertical: true)
                SecureField("Paste your Anthropic API key (sk-ant-…)", text: $keys.anthropic)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                if case .failed(let problem) = keys.anthropicCheck, problem.contains("Workspace") {
                    TextField("Workspace ID (wrkspc_…)", text: $keys.workspaceID)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))
                }
                KeyStatusLine(check: keys.anthropicCheck)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.surface))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Brand.line))
    }
}

/// Live feedback while testing: shows whether the hotkey is armed, the waveform while talking,
/// and the latest transcript.
private struct TryItPanel: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(spacing: 10) {
            switch state.phase {
            case .listening:
                Waveform(levels: state.levels)
                Text(state.liveText.isEmpty ? "Listening… let go when you're done" : state.liveText)
                    .font(.system(size: 12)).foregroundStyle(Brand.muted).lineLimit(1).truncationMode(.head)
            case .transcribing:
                ThinkingDots()
                Text("Writing…").font(.system(size: 12)).foregroundStyle(Brand.muted)
            default:
                if !state.lastTranscript.isEmpty {
                    Text(state.lastTranscript)
                        .font(.system(size: 15))
                        .foregroundStyle(Brand.ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .textSelection(.enabled)
                }
                Text(state.hotkeyActive
                     ? "Try it: hold \(state.hotkey.label) and speak"
                     : "The hotkey starts working once Accessibility is on")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(state.hotkeyActive ? Brand.ink : Brand.muted)
            }
            Button(state.phase == .listening ? "Stop" : "Or click to dictate") { state.toggleDictation() }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Brand.muted)
                .underline()
        }
        .frame(maxWidth: .infinity, minHeight: 100)
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Brand.lavender.opacity(0.35)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Brand.lavender, style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
    }
}
