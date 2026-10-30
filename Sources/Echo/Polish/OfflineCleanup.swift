import Foundation

/// Basic cleanup without an API key: drops English filler sounds, capitalizes, and adds the
/// closing punctuation. (Bengali fillers and repeated words are left alone: "ki ki" or
/// "bhalo bhalo" are usually meant.) The full Flow-style edit needs Claude or Gemini.
enum OfflineCleanup {
    private static let fillers: Set<String> = ["um", "umm", "uh", "uhh", "uhm", "er", "erm", "hmm", "hm", "mm"]

    static func clean(_ text: String) -> String {
        var result = text
            .split(separator: " ")
            .filter { !fillers.contains($0.lowercased().trimmingCharacters(in: .punctuationCharacters)) }
            .map { $0 == "i" ? "I" : $0.hasPrefix("i'") ? "I" + $0.dropFirst() : $0 }
            .joined(separator: " ")
            .replacingOccurrences(of: " ,", with: ",")
        guard let first = result.first else { return result }
        if first.isLowercase { result = first.uppercased() + result.dropFirst() }
        if let last = result.last, !".!?।".contains(last) {
            result += BanglishConverter.containsBengaliScript(result) ? "।" : "."
        }
        return result
    }
}

/// Model IDs offered in Settings, so an invalid typed name can't silently break the AI pass.
enum AIModels {
    static let claude: [(id: String, label: String)] = [
        ("claude-haiku-5-5", "Haiku 5.5 · fastest"),
        ("claude-sonnet-5-5", "Sonnet 5.5 · balanced"),
        ("claude-opus-5-5", "Opus 5.5 · best, slower"),
    ]
    static let gemini: [(id: String, label: String)] = [
        ("gemini-3.8-flash", "3.8 Flash · recommended"),
        ("gemini-3.5-flash-lite", "3.5 Flash-Lite · fastest"),
    ]

    /// Maps a free-typed name like "opus" to a real model ID.
    static func normalizedClaude(_ id: String) -> String {
        if claude.contains(where: { $0.id == id }) { return id }
        if id.localizedCaseInsensitiveContains("opus") { return "claude-opus-5-5" }
        if id.localizedCaseInsensitiveContains("sonnet") { return "claude-sonnet-5-5" }
        return "claude-haiku-5-5"
    }

    static func normalizedGemini(_ id: String) -> String {
        gemini.contains(where: { $0.id == id }) || id.hasPrefix("gemini-") ? id : "gemini-3.8-flash"
    }
}
