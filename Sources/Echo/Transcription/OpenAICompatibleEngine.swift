import Foundation

/// Cloud transcription via any OpenAI-compatible `/audio/transcriptions` endpoint:
/// Groq (whisper-large-v3-turbo, fastest/cheapest), OpenAI (gpt-4o-transcribe), or a self-hosted server.
struct OpenAICompatibleEngine: TranscriptionEngine {
    let baseURL: String
    let model: String
    let apiKey: String
    /// Forcing the language (e.g. "bn") stops Whisper from mis-detecting short Bengali clips as Hindi.
    let language: String?
    /// Vocabulary terms, sent as Whisper's spelling hint.
    var prompt: [String] = []

    func makeSession() -> DictationSession { FileSession(transcribe) }

    func transcribe(_ audioURL: URL) async throws -> String {
        let endpoint = URL(string: baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/audio/transcriptions")!
        let boundary = "echo-\(UUID().uuidString)"

        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
        }
        field("model", model)
        field("response_format", "json")
        if let language { field("language", language) }
        if !prompt.isEmpty { field("prompt", prompt.joined(separator: ", ")) }
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"audio.wav\"\r\nContent-Type: audio/wav\r\n\r\n")
        body.append(try Data(contentsOf: audioURL))
        body.append("\r\n--\(boundary)--\r\n")

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw EchoError.http(status, String(decoding: data, as: UTF8.self)) }

        struct Result: Decodable { let text: String }
        return try JSONDecoder().decode(Result.self, from: data).text
    }
}

extension Data {
    mutating func append(_ string: String) { append(Data(string.utf8)) }
}
