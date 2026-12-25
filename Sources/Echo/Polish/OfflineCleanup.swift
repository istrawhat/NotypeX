import Foundation

/// Basic cleanup without an API key: drops filler sounds and stuttered pronouns, capitalizes,
/// and adds the closing punctuation. Word fillers that can also carry meaning (মানে, to, like)
/// and intentional repetition ("ki ki", "bhalo bhalo") are left for Claude to judge.
enum OfflineCleanup {
    /// Pure hesitation sounds, never meaningful.
    private static let fillers: Set<String> = [
        "um", "umm", "ummm", "uh", "uhh", "uhm", "er", "erm", "hmm", "hmmm", "hm", "mm", "ah", "eh",
        "হুম", "হুমম", "উম", "উমম", "আঁ", "এঁ", "অ্যাঁ",
    ]

    /// Words people stutter on; a repeat of these is never intended.
    private static let stutterable: Set<String> = [
        "i", "the", "a", "to", "and", "we", "it", "is", "that", "this", "you", "my",
        "আমি", "আমার", "তুমি", "তোমার", "সে", "এটা", "ami", "amar", "tumi", "tomar",
    ]

    static func clean(_ text: String) -> String {
        var words = [Substring]()
        for word in text.split(separator: " ") {
            let bare = word.lowercased().trimmingCharacters(in: .punctuationCharacters)
            if fillers.contains(bare) {
                // "we should, hmm, go" → "we should go": the filler's commas go with it.
                if word.hasSuffix(","), let last = words.last, last.hasSuffix(",") {
                    words[words.count - 1] = last.dropLast()
                }
                continue
            }
            if let last = words.last, stutterable.contains(bare),
               last.lowercased().trimmingCharacters(in: .punctuationCharacters) == bare { continue }
            words.append(word)
        }
        var result = words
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

    static let groq: [(id: String, label: String)] = [
        ("whisper-large-v3", "Large v3 · more accurate"),
        ("whisper-large-v3-turbo", "Large v3 Turbo · faster"),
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
