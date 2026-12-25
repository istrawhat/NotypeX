import AppKit
import UniformTypeIdentifiers

// MARK: Shortcut mode

enum ShortcutMode: String, CaseIterable, Identifiable {
    /// Hold the shortcut while speaking; let go to finish.
    case hold
    /// Press once to start, again to finish (hands-free).
    case toggle
    var id: String { rawValue }
    var label: String { self == .hold ? "Hold to talk" : "Press to start / stop" }
}

// MARK: History retention

enum HistoryRetention: String, CaseIterable, Identifiable {
    case forever, month, week, day
    var id: String { rawValue }

    var label: String {
        switch self {
        case .forever: "Forever"
        case .month: "30 days"
        case .week: "7 days"
        case .day: "1 day"
        }
    }

    /// Entries older than this are removed; nil keeps everything.
    var maxAge: TimeInterval? {
        switch self {
        case .forever: nil
        case .month: 30 * 86_400
        case .week: 7 * 86_400
        case .day: 86_400
        }
    }
}

// MARK: Vocabulary

/// A name or term Echo should spell right, plus the ways it tends to be misheard.
struct VocabTerm: Codable, Identifiable, Equatable {
    var id = UUID()
    var term = ""
    /// Comma-separated mishearings, e.g. "Malushya, Malaysha".
    var soundsLike = ""

    var variants: [String] {
        soundsLike.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

/// One shared list, used by every speech engine (as hints), by Claude, and by an exact
/// "sounds like → term" replacement that works offline.
final class Vocabulary: ObservableObject {
    static let shared = Vocabulary()

    @Published var terms: [VocabTerm] = Vocabulary.load() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(terms), forKey: "vocabulary") }
    }

    var active: [VocabTerm] { terms.filter { !$0.term.trimmingCharacters(in: .whitespaces).isEmpty } }
    var termList: [String] { active.map { $0.term.trimmingCharacters(in: .whitespaces) } }

    func add() { terms.append(VocabTerm()) }
    func remove(_ term: VocabTerm) { terms.removeAll { $0.id == term.id } }

    /// Replaces each "sounds like" spelling with its term, whole words only, any case.
    func applyReplacements(_ text: String) -> String {
        var result = text
        for entry in active {
            let term = entry.term.trimmingCharacters(in: .whitespaces)
            for variant in entry.variants {
                let pattern = "(?<![\\p{L}\\p{M}])" + NSRegularExpression.escapedPattern(for: variant) + "(?![\\p{L}\\p{M}])"
                guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
                result = regex.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result),
                                                        withTemplate: NSRegularExpression.escapedTemplate(for: term))
            }
        }
        return result
    }

    /// Instruction for LLMs (Claude, Gemini), or nil when the list is empty.
    var promptNote: String? {
        guard !active.isEmpty else { return nil }
        let lines = active.map { entry -> String in
            let term = entry.term.trimmingCharacters(in: .whitespaces)
            return entry.variants.isEmpty ? "- \(term)" : "- \(term) (may be misheard as: \(entry.variants.joined(separator: ", ")))"
        }
        return "Names and terms the speaker uses. Spell them exactly like this when they're said:\n" + lines.joined(separator: "\n")
    }

    private static func load() -> [VocabTerm] {
        UserDefaults.standard.data(forKey: "vocabulary")
            .flatMap { try? JSONDecoder().decode([VocabTerm].self, from: $0) } ?? []
    }
}

// MARK: Per-app rules

enum RuleCleanup: String, Codable, CaseIterable, Identifiable {
    case standard, on, off
    var id: String { rawValue }
    var label: String { self == .standard ? "As in Settings" : self == .on ? "On" : "Off" }
}

/// The default writing style (Settings). Borrowed from Wispr Blow: formal, casual, very casual.
enum WritingStyle: String, Codable, CaseIterable, Identifiable {
    case asSpoken, casual, veryCasual, formal
    var id: String { rawValue }
    var label: String {
        switch self {
        case .asSpoken: "As spoken"
        case .casual: "Casual"
        case .veryCasual: "Very casual"
        case .formal: "Formal"
        }
    }

    var example: String {
        switch self {
        case .asSpoken: "Punctuation fixed, words untouched."
        case .casual: "Hey, are you free later? Let's catch up"
        case .veryCasual: "hey are you free later lets catch up"
        case .formal: "Hello, are you available later? Let us catch up."
        }
    }

    /// Extra instruction for the cleanup model, or nil for "as spoken".
    var note: String? {
        switch self {
        case .asSpoken: nil
        case .casual:
            "Keep it casual like a chat message: short sentences, no formal greetings or sign-offs, " +
                "and no full stop at the end of a one-sentence message. Keep the speaker's words."
        case .veryCasual:
            "Make it read like a quick text message: all lowercase (except names and Bengali), " +
                "minimal punctuation, no full stops at the end. Keep the speaker's words."
        case .formal:
            "This text goes into an email or document. Use complete sentences with proper capitalization and " +
                "punctuation, and paragraph breaks where the speaker changes topic. Keep the speaker's words and meaning."
        }
    }
}

enum RuleStyle: String, Codable, CaseIterable, Identifiable {
    case standard, casual, veryCasual, formal, custom
    var id: String { rawValue }
    var label: String {
        switch self {
        case .standard: "Default style"
        case .casual: "Casual"
        case .veryCasual: "Very casual"
        case .formal: "Formal"
        case .custom: "Custom…"
        }
    }
}

/// How dictation is processed when a particular app is in front.
struct AppRule: Codable, Identifiable, Equatable {
    var id = UUID()
    var bundleID: String
    var name: String
    var cleanup: RuleCleanup = .standard
    var style: RuleStyle = .standard
    var instructions = ""

    /// Extra instruction for the cleanup model, or nil to use the default style.
    var styleNote: String? {
        switch style {
        case .standard: nil
        case .casual: WritingStyle.casual.note
        case .veryCasual: WritingStyle.veryCasual.note
        case .formal: WritingStyle.formal.note
        case .custom:
            instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : instructions
        }
    }
}

final class AppRules: ObservableObject {
    static let shared = AppRules()

    @Published var rules: [AppRule] = AppRules.load() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(rules), forKey: "appRules") }
    }

    func rule(for bundleID: String?) -> AppRule? {
        guard let bundleID else { return nil }
        return rules.first { $0.bundleID == bundleID }
    }

    func remove(_ rule: AppRule) { rules.removeAll { $0.id == rule.id } }

    /// Picks an app from /Applications and adds a rule for it.
    @MainActor
    func addFromPicker() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.message = "Choose an app to give its own dictation style"
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url,
              let bundleID = Bundle(url: url)?.bundleIdentifier else { return }
        add(bundleID: bundleID, name: FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""))
    }

    func add(bundleID: String, name: String) {
        guard rule(for: bundleID) == nil else { return }
        rules.append(AppRule(bundleID: bundleID, name: name))
    }

    static func icon(for bundleID: String) -> NSImage {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSWorkspace.shared.icon(for: .application)
    }

    private static func load() -> [AppRule] {
        UserDefaults.standard.data(forKey: "appRules")
            .flatMap { try? JSONDecoder().decode([AppRule].self, from: $0) } ?? []
    }
}
