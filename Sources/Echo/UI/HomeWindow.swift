import AppKit
import SwiftUI

/// Echo's main window: opens at launch and from the Dock icon. Closing it keeps Echo running
/// in the menu bar, so the hotkey keeps working.
@MainActor
final class HomeWindowController {
    static let shared = HomeWindowController()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 780, height: 560),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = "Echo"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .aqua)
            window.backgroundColor = NSColor(Brand.cream)
            window.minSize = NSSize(width: 700, height: 480)
            window.contentView = NSHostingView(rootView: HomeView().environmentObject(AppState.shared))
            window.center()
            window.setFrameAutosaveName("EchoHome")
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

struct HomeView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header
            HStack(alignment: .top, spacing: 22) {
                dictatePanel
                    .frame(width: 320)
                HistoryPanel()
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 38)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Brand.cream.ignoresSafeArea())
        .environment(\.colorScheme, .light)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 0) {
                Text("Echo").font(Brand.display(30)).foregroundStyle(Brand.ink)
                Text("Don't type, just speak.").font(Brand.display(14, italic: true)).foregroundStyle(Brand.muted)
            }
            Spacer()
            StatusChip()
            SettingsLink { Label("Settings", systemImage: "gearshape") }
                .buttonStyle(OutlineButtonStyle())
        }
    }

    private var dictatePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(text: "DICTATE")
            if !state.isReady {
                Button { OnboardingController.shared.show() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Brand.coral)
                        Text("Finish setup to start dictating").font(.system(size: 12.5, weight: .medium))
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Brand.muted)
                    }
                    .foregroundStyle(Brand.ink)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.coral.opacity(0.1)))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Brand.coral.opacity(0.3)))
                }
                .buttonStyle(PressableStyle())
            }
            TalkButton()
            LanguageSwitch()
            CleanupToggle()
            Text("Works in any app: hold the shortcut, speak, let go. Change the shortcut in Settings → General.")
                .font(.system(size: 11.5))
                .foregroundStyle(Brand.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
    }
}

/// Every recent dictation, full text, click to copy.
private struct HistoryPanel: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionLabel(text: "HISTORY")
                Spacer()
                if !state.history.isEmpty {
                    Button("Clear") { state.history.removeAll() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Brand.muted)
                }
            }

            if state.history.isEmpty {
                VStack(spacing: 6) {
                    Text("Nothing yet").font(Brand.display(20, italic: true)).foregroundStyle(Brand.ink)
                    Text("Your dictations will appear here.").font(.system(size: 12)).foregroundStyle(Brand.muted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Brand.surface))
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(Array(state.history.enumerated()), id: \.offset) { _, text in
                            HistoryRow(text: text)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct HistoryRow: View {
    @EnvironmentObject var state: AppState
    let text: String

    var body: some View {
        let copied = state.justCopied == text
        HStack(alignment: .top, spacing: 12) {
            Text(text)
                .font(.system(size: 13.5))
                .foregroundStyle(Brand.ink)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Button { state.copyToClipboard(text) } label: {
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(copied ? Brand.teal : Brand.muted)
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.surface))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Brand.line))
    }
}

private struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(Brand.muted)
    }
}
