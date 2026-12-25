import Foundation

/// Cloud transcription with OpenAI's Whisper on Groq: very fast, with a free tier.
struct GroqEngine: TranscriptionEngine {
    let apiKey: String
    let model: String
    /// Forcing the language (e.g. "bn") stops Whisper from mistaking short Bengali clips for Hindi.
    let language: String?
    /// Vocabulary terms, sent as Whisper's spelling hint.
    var vocabulary: [String] = []

    func makeSession() -> DictationSession { FileSession(transcribe) }

    func transcribe(_ audioURL: URL) async throws -> String {
        let boundary = "dictation-\(UUID().uuidString)"
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
        }
        field("model", model)
        field("response_format", "json")
        field("temperature", "0")
        if let language { field("language", language) }
        if !vocabulary.isEmpty { field("prompt", String(vocabulary.joined(separator: ", ").prefix(600))) }
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"audio.wav\"\r\nContent-Type: audio/wav\r\n\r\n")
        body.append(try Data(contentsOf: audioURL))
        body.append("\r\n--\(boundary)--\r\n")

        var request = URLRequest(url: URL(string: "https://api.groq.com/openai/v1/audio/transcriptions")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            struct APIError: Decodable { struct Detail: Decodable { let message: String }; let error: Detail }
            let message = (try? JSONDecoder().decode(APIError.self, from: data))?.error.message
            throw EchoError.http(status, message ?? String(decoding: data, as: UTF8.self))
        }
        struct Result: Decodable { let text: String }
        return try JSONDecoder().decode(Result.self, from: data).text
    }
}
