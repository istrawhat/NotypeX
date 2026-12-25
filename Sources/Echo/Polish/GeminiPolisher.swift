import Foundation

/// Cleanup with Gemini: same instructions as Claude, on the user's Gemini key.
struct GeminiPolisher: TextProcessor {
    let apiKey: String
    let model: String

    func process(_ text: String, pass: TextPass) async throws -> String {
        guard let system = Prompts.textPass(pass) else { return text }
        let output = try await GeminiClient(apiKey: apiKey, model: model).generate(system: system, parts: [["text": text]])
        return output.isEmpty ? text : output
    }
}
