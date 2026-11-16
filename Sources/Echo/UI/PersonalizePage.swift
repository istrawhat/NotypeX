import AppKit
import SwiftUI

/// Vocabulary and per-app rules: how Echo adapts to the user's words and apps.
struct PersonalizePage: View {
    @ObservedObject private var vocabulary = Vocabulary.shared
    @ObservedObject private var rules = AppRules.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageTitle(title: "Personalize", subtitle: "Teach Echo your words, and how each app should read.")

            SettingsCard(icon: "character.book.closed", title: "Vocabulary",
                         subtitle: "Names and terms Echo should spell right: people, places, products. Add the ways they get misheard and Echo fixes them every time. Every engine and Claude use this list.") {
                if vocabulary.terms.isEmpty {
                    Text("No terms yet. Try Malaysia with “Malushya”, or your company name.")
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                } else {
                    HStack {
                        Text("Term").frame(width: 190, alignment: .leading)
                        Text("Sounds like (comma-separated)")
                        Spacer()
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Brand.muted)
                    ForEach($vocabulary.terms) { $term in
                        HStack(spacing: 8) {
                            TextField("Malaysia", text: $term.term)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 190)
                            TextField("Malushya, malaysha", text: $term.soundsLike)
                                .textFieldStyle(.roundedBorder)
                            RemoveButton { vocabulary.remove(term) }
                        }
                    }
                }
                HStack {
                    Button { vocabulary.add() } label: { Label("Add term", systemImage: "plus") }
                        .buttonStyle(LavenderButtonStyle())
                    Spacer()
                    Text("With ElevenLabs, sending terms costs about 20% more per minute.")
                        .font(.system(size: 11))
                        .foregroundStyle(Brand.muted)
                }
            }

            SettingsCard(icon: "app.badge", title: "App rules",
                         subtitle: "Give an app its own cleanup and style, for example casual in WhatsApp and formal in Mail. Styles use Claude. Other apps follow Settings.") {
                if rules.rules.isEmpty {
                    Text("No app rules yet.")
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                }
                ForEach($rules.rules) { $rule in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Image(nsImage: AppRules.icon(for: rule.bundleID))
                                .resizable()
                                .frame(width: 26, height: 26)
                            Text(rule.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Brand.ink)
                                .frame(width: 130, alignment: .leading)
                                .lineLimit(1)
                            Picker("Cleanup", selection: $rule.cleanup) {
                                ForEach(RuleCleanup.allCases) { Text($0.label).tag($0) }
                            }
                            .frame(width: 190)
                            Picker("Style", selection: $rule.style) {
                                ForEach(RuleStyle.allCases) { Text($0.label).tag($0) }
                            }
                            .frame(width: 170)
                            Spacer(minLength: 0)
                            RemoveButton { rules.remove(rule) }
                        }
                        if rule.style == .custom {
                            TextField("How should text read in \(rule.name)? e.g. “Always reply in Banglish, all lowercase.”",
                                      text: $rule.instructions)
                                .textFieldStyle(.roundedBorder)
                                .padding(.leading, 36)
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.cream))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Brand.line))
                }
                Button { rules.addFromPicker() } label: { Label("Add app…", systemImage: "plus") }
                    .buttonStyle(LavenderButtonStyle())
            }
        }
        .frame(maxWidth: 700, alignment: .leading)
    }
}

private struct RemoveButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Brand.muted)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Brand.line.opacity(0.7)))
        }
        .buttonStyle(.plain)
        .help("Remove")
    }
}
