import AppKit
import SwiftUI

/// Floating black pill at the bottom of the screen that shows listening / transcribing state.
/// Non-activating so it never steals focus from the app you're dictating into.
@MainActor
final class HUDController {
    private var panel: NSPanel?
    // Room for the pill to grow with live text; the transparent rest ignores the mouse.
    private static let size = NSSize(width: 520, height: 64)

    func show(state: AppState) {
        if panel == nil {
            let panel = NSPanel(
                contentRect: NSRect(origin: .zero, size: Self.size),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.level = .statusBar
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false // the pill draws its own shadow
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.contentView = NSHostingView(rootView: HUDView().environmentObject(state))
            self.panel = panel
        }
        guard let panel, let screen = NSScreen.main else { return }
        let frame = screen.visibleFrame
        let origin = NSPoint(x: frame.midX - Self.size.width / 2, y: frame.minY + 28)

        if !panel.isVisible {
            // Rise in from slightly below.
            panel.alphaValue = 0
            panel.setFrameOrigin(NSPoint(x: origin.x, y: origin.y - 10))
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
                panel.animator().setFrameOrigin(origin)
            }
        }
    }

    func hide() {
        guard let panel, panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.14
            panel.animator().alphaValue = 0
        }, completionHandler: {
            Task { @MainActor in panel.orderOut(nil) }
        })
    }
}

struct HUDView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(spacing: 12) {
            switch state.phase {
            case .listening:
                PulsingDot()
                if state.isEditing {
                    Label("Edit", systemImage: "pencil")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Brand.goldOnDark)
                }
                if state.handsFree {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.7))
                        .help("Hands-free: press the shortcut to finish, Esc to cancel")
                }
                if state.liveText.isEmpty {
                    Waveform(levels: state.levels, color: Brand.goldOnDark)
                } else {
                    Waveform(levels: Array(state.levels.suffix(8)), color: Brand.goldOnDark)
                    LiveText(text: state.liveText)
                }
            case .transcribing:
                ThinkingDots(color: .white)
                if state.liveText.isEmpty {
                    Text(state.isEditing ? "Editing…" : "Writing…").foregroundStyle(.white.opacity(0.8))
                } else {
                    LiveText(text: state.liveText)
                }
            case .notice(let message):
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Brand.goldOnDark)
                Text(message).lineLimit(1).foregroundStyle(.white.opacity(0.9))
            case .error(let message):
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Brand.coral)
                Text(message).lineLimit(1).foregroundStyle(.white.opacity(0.9))
            case .idle:
                EmptyView()
            }
        }
        .font(.system(size: 12.5, weight: .medium))
        .padding(.horizontal, 18)
        .frame(height: 40)
        .background {
            Capsule()
                .fill(Brand.pill)
                .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 10, y: 3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The words heard so far; the oldest fall off the left edge as you keep talking.
struct LiveText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white.opacity(0.92))
            .lineLimit(1)
            .truncationMode(.head)
            .frame(maxWidth: 340, alignment: .leading)
            .animation(.easeOut(duration: 0.15), value: text)
    }
}

/// Scrolling bars: newest level enters on the right, so the pill "echoes" your voice.
struct Waveform: View {
    let levels: [Float]
    var color: Color = Brand.ink

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                Capsule()
                    .fill(color)
                    .frame(width: 3, height: max(3, CGFloat(level) * 24))
            }
        }
        .frame(height: 26)
        .animation(.easeOut(duration: 0.09), value: levels)
    }
}

struct PulsingDot: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let pulse = (sin(t * 4) + 1) / 2
            Circle()
                .fill(Brand.coral)
                .frame(width: 8, height: 8)
                .opacity(0.55 + pulse * 0.45)
        }
    }
}

struct ThinkingDots: View {
    var color: Color = Brand.ink

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3) { i in
                    let phase = (sin(t * 5 - Double(i) * 0.7) + 1) / 2
                    Circle()
                        .fill(color)
                        .frame(width: 5, height: 5)
                        .opacity(0.3 + phase * 0.7)
                        .offset(y: -phase * 2.5)
                }
            }
        }
    }
}
