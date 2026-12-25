import AppKit
import SwiftUI

/// When there's no text field to paste into, show what was said with a Copy button
/// (like Wispr Flow). Clickable, but never steals focus.
@MainActor
final class TranscriptCardController {
    private var panel: NSPanel?
    private let model = TranscriptCardModel()
    private var dismissal: DispatchWorkItem?

    func show(_ text: String, title: String = "No text field found. Here's what you said", seconds: TimeInterval = 20) {
        model.text = text
        model.title = title
        model.copied = false
        model.onCopy = { [weak self] in self?.copy() }
        model.onClose = { [weak self] in self?.hide() }

        if panel == nil {
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 420, height: 160),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.level = .statusBar
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.becomesKeyOnlyIfNeeded = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.contentView = NSHostingView(rootView: TranscriptCardView(model: model))
            self.panel = panel
        }
        guard let panel, let screen = NSScreen.main, let content = panel.contentView else { return }
        let size = content.fittingSize
        let frame = screen.visibleFrame
        panel.setFrame(NSRect(x: frame.midX - size.width / 2, y: frame.minY + 28, width: size.width, height: size.height),
                       display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            panel.animator().alphaValue = 1
        }
        scheduleDismissal(after: seconds)
    }

    func hide() {
        dismissal?.cancel()
        guard let panel, panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.15
            panel.animator().alphaValue = 0
        }, completionHandler: {
            Task { @MainActor in panel.orderOut(nil) }
        })
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(model.text, forType: .string)
        model.copied = true
        scheduleDismissal(after: 1.2)
    }

    private func scheduleDismissal(after seconds: TimeInterval) {
        dismissal?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        dismissal = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}

final class TranscriptCardModel: ObservableObject {
    @Published var text = ""
    @Published var title = ""
    @Published var copied = false
    var onCopy: () -> Void = {}
    var onClose: () -> Void = {}
}

struct TranscriptCardView: View {
    @ObservedObject var model: TranscriptCardModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(model.title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Brand.muted)
                Spacer()
                Button(action: model.onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Brand.muted)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Brand.line.opacity(0.7)))
                }
                .buttonStyle(.plain)
            }

            Text(model.text)
                .font(.system(size: 15))
                .foregroundStyle(Brand.ink)
                .textSelection(.enabled)
                .lineLimit(8)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Button(action: model.onCopy) {
                    Label(model.copied ? "Copied" : "Copy", systemImage: model.copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(18)
        .frame(width: 420, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Brand.canvas)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Brand.line))
                .shadow(color: .black.opacity(0.18), radius: 16, y: 6)
        }
        .padding(20) // room for the shadow inside the panel
    }
}

/// Subtle press feedback for custom buttons.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
