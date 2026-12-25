import Foundation

/// Minimal Gemini `generateContent` client, shared by the Gemini speech engine and text pass.
struct GeminiClient {
    let apiKey: String
    let model: String

    func generate(system: String, parts: [[String: Any]], requireComplete: Bool = false) async throws -> String {
        do {
            return try await send(system: system, parts: parts, lowThinking: true, requireComplete: requireComplete)
        } catch EchoError.http(let status, _) where status == 400 {
            // Older models reject thinkingLevel; retry with the model's default thinking.
            return try await send(system: system, parts: parts, lowThinking: false, requireComplete: requireComplete)
        } catch EchoError.http(let status, _) where status == 503 {
            // "High demand" usually clears in a moment; one quick retry.
            try await Task.sleep(nanoseconds: 700_000_000)
            return try await send(system: system, parts: parts, lowThinking: true, requireComplete: requireComplete)
        }
    }

    private func send(system: String, parts: [[String: Any]], lowThinking: Bool, requireComplete: Bool) async throws -> String {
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
                let finishReason: String?
            }
            let candidates: [Candidate]?
        }
        let candidate = try JSONDecoder().decode(Response.self, from: data).candidates?.first
        if requireComplete, candidate?.finishReason != "STOP" { throw EchoError.editIncomplete }
        let parts = candidate?.content?.parts ?? []
        return parts.filter { $0.thought != true }.compactMap(\.text).joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
