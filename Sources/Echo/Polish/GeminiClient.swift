import Foundation

/// Minimal Gemini `generateContent` client, shared by the Gemini speech engine and text pass.
struct GeminiClient {
    let apiKey: String
    let model: String

    func generate(system: String, parts: [[String: Any]]) async throws -> String {
        do {
            return try await send(system: system, parts: parts, lowThinking: true)
        } catch EchoError.http(let status, _) where status == 400 {
            // Older models reject thinkingLevel; retry with the model's default thinking.
            return try await send(system: system, parts: parts, lowThinking: false)
        }
    }

    private func send(system: String, parts: [[String: Any]], lowThinking: Bool) async throws -> String {
        let endpoint = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent")!
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("application/json", forHTTPHeaderField: "content-type")

        var body: [String: Any] = [
            "system_instruction": ["parts": [["text": system]]],
            "contents": [["role": "user", "parts": parts]],
        ]
        // Dictation needs speed, not deep reasoning.
        if lowThinking { body["generationConfig"] = ["thinkingConfig": ["thinkingLevel": "low"]] }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw EchoError.http(status, String(decoding: data, as: UTF8.self)) }

        struct Response: Decodable {
            struct Candidate: Decodable {
                struct Content: Decodable {
                    struct Part: Decodable { let text: String?; let thought: Bool? }
                    let parts: [Part]?
                }
                let content: Content?
            }
            let candidates: [Candidate]?
        }
        let parts = try JSONDecoder().decode(Response.self, from: data).candidates?.first?.content?.parts ?? []
        return parts.filter { $0.thought != true }.compactMap(\.text).joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
