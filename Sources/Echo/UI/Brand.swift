import AppKit
import SwiftUI

/// NotypeX's palette: clean neutrals, ink black and one champagne-gold accent.
/// Gold marks what's chosen or live, ink is for actions, green only means "ready", red only
/// means recording or a problem. Every color has a dark-mode twin.
enum Brand {
    static let canvas = Color.dynamic(light: 0xFAFAF9, dark: 0x0F0F11) // window background
    static let sidebar = Color.dynamic(light: 0xF2F1EE, dark: 0x151517)
    static let surface = Color.dynamic(light: 0xFFFFFF, dark: 0x1A1A1D) // cards
    static let line = Color.dynamic(light: 0xE8E6E1, dark: 0x2B2B30) // hairlines, inactive fills
    static let ink = Color.dynamic(light: 0x151517, dark: 0xF4F3F0) // primary text
    static let muted = Color.dynamic(light: 0x6B6A6F, dark: 0x9D9CA3) // secondary text
    static let keycap = Color.dynamic(light: 0xFFFFFF, dark: 0x29292E)
    static let raised = Color.dynamic(light: 0xFFFFFF, dark: 0x2A2A2F) // selected segment or nav item

    static let gold = Color.dynamic(light: 0xB4842F, dark: 0xE3BC72)
    /// Gold for small text and tags: dark enough to read on white.
    static let goldText = Color.dynamic(light: 0x80591A, dark: 0xE3BC72)
    /// Gold on surfaces that are black in both modes (the pill, the Home hero).
    static let goldOnDark = Color(hex: 0xE9C883)
    static let ready = Color.dynamic(light: 0x1C7A52, dark: 0x63D19E)
    static let coral = Color.dynamic(light: 0xD93A2F, dark: 0xFF6B5E) // recording, problems

    static let pill = Color(hex: 0x131315) // the dictation pill is black in both modes
    static let hero = LinearGradient(colors: [Color(hex: 0x2A2723), Color(hex: 0x131315)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)

    static let canvasNS = NSColor.dynamic(light: 0xFAFAF9, dark: 0x0F0F11)

    /// Headline type: the system face, semibold; it tightens itself at large sizes.
    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold) }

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

/// Primary action: solid ink.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(Brand.canvas)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Brand.ink))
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

/// System / Light / Dark, applied app-wide.
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

extension NSColor {
    static func dynamic(light: UInt32, dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
    }
}

extension Color {
    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: .dynamic(light: light, dark: dark))
    }

    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
