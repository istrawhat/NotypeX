import Foundation

/// Cloud transcription with Gemini's audio understanding. Strongest option for বাংলা: it writes
/// Bengali script directly, and can apply cleanup in the same request (no second round trip).
struct GeminiEngine: TranscriptionEngine {
    let apiKey: String
    let model: String
    let language: DictationLanguage
    let cleanup: Bool
    var vocabulary: String?
    var style: String?
    var nearby: String?

    func makeSession() -> DictationSession { FileSession(transcribe) }

    func transcribe(_ audioURL: URL) async throws -> String {
        let audio = try Data(contentsOf: audioURL).base64EncodedString()
        return try await GeminiClient(apiKey: apiKey, model: model).generate(
            system: Prompts.transcription(language: language, cleanup: cleanup, vocabulary: vocabulary,
                                          style: style, nearby: nearby),
            parts: [
                ["inline_data": ["mime_type": "audio/wav", "data": audio]],
                ["text": "Transcribe this dictation."],
            ]
        )
    }
}
