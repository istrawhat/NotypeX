import SwiftUI

// Shared building blocks for the main window: quiet grouped lists in the style of System
// Settings.

/// Page heading with a short plain subtitle.
struct PageTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Brand.display(28)).tracking(-0.4).foregroundStyle(Brand.ink)
            if let subtitle {
                Text(subtitle).font(.system(size: 13)).foregroundStyle(Brand.muted)
            }
        }
        .padding(.bottom, 4)
    }
}

/// A titled group of rows on one rounded surface. Put `RowDivider()` between rows.
struct SettingsGroup<Content: View>: View {
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title { SectionLabel(title) }
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface()
            if let footer {
                Text(footer)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Brand.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }
}

extension View {
    /// The one card look: white (or charcoal), a hairline edge and a barely-there shadow.
    func cardSurface(radius: CGFloat = 14) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Brand.surface)
            .shadow(color: .black.opacity(0.04), radius: 6, y: 2))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Brand.line))
    }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.3)
            .foregroundStyle(Brand.muted)
            .padding(.horizontal, 4)
    }
}

struct RowDivider: View {
    var body: some View { Rectangle().fill(Brand.line).frame(height: 1) }
}

/// One setting: label (and optional hint) on the left, control on the right.
struct SettingRow<Control: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Brand.ink)
                if let detail {
                    Text(detail).font(.system(size: 11.5)).foregroundStyle(Brand.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.vertical, 11)
    }
}

/// Small rounded label: "Offline", "বাংলা", "Needs key".
struct Tag: View {
    let text: String
    var tint: Color = Brand.muted

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(tint.opacity(0.12)))
    }
}

/// A switch tinted with the accent gold.
struct EchoToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        Toggle("", isOn: $isOn).toggleStyle(.switch).labelsHidden().tint(Brand.gold)
    }
}
