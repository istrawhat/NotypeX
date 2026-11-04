import Foundation

/// Claude text pass: Flow-style cleanup and/or Banglish → বাংলা.
struct AnthropicPolisher: TextProcessor {
    let apiKey: String
    let model: String

    /// Keys created at the organization level (not inside a workspace) must name the workspace
    /// to bill. Optional; set in Settings → AI Cleanup.
    static var workspaceID: String? {
        let id = UserDefaults.standard.string(forKey: "anthropicWorkspaceID")?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return id.isEmpty ? nil : id
    }

    static func request(apiKey: String, body: [String: Any]) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        if let workspaceID { request.setValue(workspaceID, forHTTPHeaderField: "anthropic-workspace-id") }
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return request
    }

    /// Catches the common mix-ups before calling the API. Only the key's shape is inspected.
    static func formatProblem(_ key: String) -> String? {
        if key.hasPrefix("sk-ant-oat") {
            return "This is a Claude subscription login token, not an API key. Create an API key at console.anthropic.com → API Keys"
        }
        if !key.hasPrefix("sk-ant-") {
            return "This doesn't look like an Anthropic API key (they start with sk-ant-api…)"
        }
        if key.unicodeScalars.contains(where: { !$0.isASCII || CharacterSet.whitespacesAndNewlines.contains($0) }) {
            return "The key contains spaces or hidden characters. Copy it again"
        }
        if key.count < 90 {
            return "The key looks cut off (too short). Copy the whole key again"
        }
        return nil
    }

    /// Cheapest possible request to tell a working key from a rejected one.
    static func verify(apiKey: String) async -> KeyCheck {
        if let problem = formatProblem(apiKey) {
            Log.app.error("Claude key format problem: \(problem, privacy: .public)")
            return .failed(problem)
        }
        let request = request(apiKey: apiKey, body: [
            "model": "claude-haiku-5-5", "max_tokens": 1, "messages": [["role": "user", "content": "hi"]],
        ])
        guard let (data, response) = try? await URLSession.shared.data(for: request) else {
            return .failed("Couldn't reach Anthropic. Check your internet")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        // Anthropic's own message is the most useful thing to show ("credit balance is too low", …).
        struct APIError: Decodable { struct Detail: Decodable { let message: String }; let error: Detail }
        let message = (try? JSONDecoder().decode(APIError.self, from: data))?.error.message ?? "error \(status)"
        Log.app.notice("Claude key check: \(status == 200 ? "OK" : "\(status) \(message)", privacy: .public)")
        switch status {
        case 200: return .valid
        case 401: return .failed("Anthropic rejected this key (\(message)). Create a new key at console.anthropic.com")
        case _ where message.contains("workspace"):
            return .failed(workspaceID == nil
                ? "This key isn't inside a workspace. Create a key in a workspace at console.anthropic.com, or enter your Workspace ID below"
                : "Anthropic didn't accept that Workspace ID. Check it in console.anthropic.com → Settings → Workspaces")
        default: return .failed("Anthropic says: \(message)")
        }
    }

    func process(_ text: String, cleanup: Bool, toBengaliScript: Bool, englishToLatin: Bool) async throws -> String {
        guard let system = Prompts.textPass(cleanup: cleanup, toBengaliScript: toBengaliScript,
                                            englishToLatin: englishToLatin) else { return text }

        let request = Self.request(apiKey: apiKey, body: [
            "model": model,
            "max_tokens": 2048,
            "system": system,
            "messages": [["role": "user", "content": text]],
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            if let problem = Self.formatProblem(apiKey) {
                Log.app.error("Claude key format problem: \(problem, privacy: .public)")
            }
            throw EchoError.http(status, String(decoding: data, as: UTF8.self))
        }

        struct Response: Decodable {
            struct Block: Decodable { let type: String; let text: String? }
            let content: [Block]
        }
        let blocks = try JSONDecoder().decode(Response.self, from: data).content
        let output = blocks.compactMap(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
        return output.isEmpty ? text : output
    }
}
