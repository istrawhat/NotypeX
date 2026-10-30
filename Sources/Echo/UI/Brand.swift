import AppKit
import SwiftUI

/// Echo's palette: warm cream paper, ink-black type, lavender for actions, deep teal for
/// "ready", coral for recording. The live indicator is a black pill with white bars.
enum Brand {
    static let cream = Color(hex: 0xFFFFEB)
    static let surface = Color(hex: 0xF5F5E1) // cards on cream
    static let line = Color(hex: 0xE4E4D0) // hairlines, inactive fills
    static let ink = Color(hex: 0x1A1A1A)
    static let muted = Color(hex: 0x71716E)
    static let lavender = Color(hex: 0xF0D7FF)
    static let teal = Color(hex: 0x034F46)
    static let coral = Color(hex: 0xFF6C4C)

    /// Headline type: an elegant serif, like a printed page.
    static func display(_ size: CGFloat, italic: Bool = false) -> Font {
        let font = Font.system(size: size, weight: .regular, design: .serif)
        return italic ? font.italic() : font
    }

    /// The icon's waveform: a voice that trails off into its echo.
    static let glyphHeights: [CGFloat] = [0.35, 0.7, 1.0, 0.62, 0.38]
    static let glyphAlphas: [CGFloat] = [1, 1, 1, 0.75, 0.5]

    /// Menu bar glyph. Idle is a template image so it follows the menu bar's light/dark tint;
    /// while listening it turns coral.
    static func menuBarGlyph(lit: Bool, dimmed: Bool = false) -> NSImage {
        let size = NSSize(width: 18, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let barWidth: CGFloat = 2.2, gap: CGFloat = 1.6
            let total = CGFloat(glyphHeights.count) * barWidth + CGFloat(glyphHeights.count - 1) * gap
            var x = (rect.width - total) / 2
            for (i, h) in glyphHeights.enumerated() {
                let height = rect.height * 0.9 * h
                let bar = CGRect(x: x, y: (rect.height - height) / 2, width: barWidth, height: height)
                let color = lit ? NSColor(Brand.coral) : NSColor.black
                ctx.setFillColor(color.withAlphaComponent(glyphAlphas[i] * (dimmed ? 0.45 : 1)).cgColor)
                ctx.addPath(CGPath(roundedRect: bar, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil))
                ctx.fillPath()
                x += barWidth + gap
            }
            return true
        }
        image.isTemplate = !lit
        return image
    }
}

/// Primary action: lavender pill with ink text.
struct LavenderButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(Brand.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Brand.lavender))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Secondary action: ink outline.
struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Brand.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Brand.ink.opacity(0.2)))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
