import Foundation

/// Cloud transcription with ElevenLabs Scribe v2, the most accurate engine for বাংলা in
/// published benchmarks. It hears the audio itself (no Banglish step) and writes Bengali script.
struct ElevenLabsEngine: TranscriptionEngine {
    let apiKey: String
    /// ISO-639-1 hint ("bn", "en"); nil lets Scribe detect the language.
    let language: String?
    /// Vocabulary terms Scribe should favor (billed at +20% when sent).
    var keyterms: [String] = []

    func makeSession() -> DictationSession { FileSession(transcribe) }

    func transcribe(_ audioURL: URL) async throws -> String {
        let boundary = "echo-\(UUID().uuidString)"
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
        }
        field("model_id", "scribe_v2")
        field("tag_audio_events", "false")
        field("timestamps_granularity", "none")
        if let language { field("language_code", language) }
        // Scribe limits: 50 characters and 5 words per term; some brackets aren't allowed.
        for term in keyterms.prefix(1000) {
            let cleaned = String(term.filter { !"<>{}[]\\".contains($0) }.prefix(50))
            if !cleaned.isEmpty, cleaned.split(separator: " ").count <= 5 { field("keyterms", cleaned) }
        }
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"audio.wav\"\r\nContent-Type: audio/wav\r\n\r\n")
        body.append(try Data(contentsOf: audioURL))
        body.append("\r\n--\(boundary)--\r\n")

        var request = URLRequest(url: URL(string: "https://api.elevenlabs.io/v1/speech-to-text")!)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            // ElevenLabs errors look like {"detail": {"status": "...", "message": "..."}}.
            struct APIError: Decodable { struct Detail: Decodable { let message: String? }; let detail: Detail }
            let message = (try? JSONDecoder().decode(APIError.self, from: data))?.detail.message
            throw EchoError.http(status, message ?? String(decoding: data, as: UTF8.self))
        }
        struct Result: Decodable { let text: String }
        return try JSONDecoder().decode(Result.self, from: data).text
    }
}

extension Data {
    mutating func append(_ string: String) { append(Data(string.utf8)) }
}
