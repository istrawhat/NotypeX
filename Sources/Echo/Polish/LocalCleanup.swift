import CryptoKit
import Foundation

/// A small language model that cleans up dictation on this Mac, with no API key: Qwen3.5 in
/// GGUF form, run by llama.cpp's `llama-server` on 127.0.0.1. Idea borrowed from Wispr Blow.
struct CleanupModel: Identifiable, Equatable {
    let id: String
    let name: String
    let note: String
    let sizeLabel: String
    let file: String
    let url: URL
    let sha256: String
    let page: URL

    static let all: [CleanupModel] = [
        CleanupModel(
            id: "qwen3.5-2b", name: "Qwen3.5 2B",
            note: "Recommended. Quick and cleans reliably; may miss some repeated words.",
            sizeLabel: "1.3 GB", file: "Qwen3.5-2B-Q4_K_M.gguf",
            url: URL(string: "https://huggingface.co/unsloth/Qwen3.5-2B-GGUF/resolve/f6d5376be1edb4d416d56da11e5397a961aca8ae/Qwen3.5-2B-Q4_K_M.gguf")!,
            sha256: "aaf42c8b7c3cab2bf3d69c355048d4a0ee9973d48f16c731c0520ee914699223",
            page: URL(string: "https://huggingface.co/Qwen/Qwen3.5-2B")!),
        CleanupModel(
            id: "qwen3.5-4b", name: "Qwen3.5 4B",
            note: "More careful: catches repeated words and corrections the 2B misses. A bit slower.",
            sizeLabel: "2.7 GB", file: "Qwen3.5-4B-Q4_K_M.gguf",
            url: URL(string: "https://huggingface.co/unsloth/Qwen3.5-4B-GGUF/resolve/e87f176479d0855a907a41277aca2f8ee7a09523/Qwen3.5-4B-Q4_K_M.gguf")!,
            sha256: "00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4",
            page: URL(string: "https://huggingface.co/Qwen/Qwen3.5-4B")!),
        CleanupModel(
            id: "qwen3.5-0.8b", name: "Qwen3.5 0.8B",
            note: "Quickest, but sometimes answers the text instead of cleaning it.",
            sizeLabel: "0.5 GB", file: "Qwen3.5-0.8B-Q4_K_M.gguf",
            url: URL(string: "https://huggingface.co/unsloth/Qwen3.5-0.8B-GGUF/resolve/6ab461498e2023f6e3c1baea90a8f0fe38ab64d0/Qwen3.5-0.8B-Q4_K_M.gguf")!,
            sha256: "bd258782e35f7f458f8aced1adc053e6e92e89bc735ba3be89d38a06121dc517",
            page: URL(string: "https://huggingface.co/Qwen/Qwen3.5-0.8B")!),
    ]

    static func find(_ id: String) -> CleanupModel { all.first { $0.id == id } ?? all[0] }
}

/// Downloads cleanup models and keeps one `llama-server` running for the chosen model.
@MainActor
final class LocalCleanup: ObservableObject {
    static let shared = LocalCleanup()

    enum FileStatus: Equatable {
        case notDownloaded
        case downloading(Double)
        case verifying
        case downloaded
        case failed(String)
    }

    enum ServerStatus: Equatable {
        case stopped, starting, ready
        case failed(String)
    }

    @Published private(set) var files: [String: FileStatus] = [:]
    @Published private(set) var server: ServerStatus = .stopped
    /// The model Echo uses for cleanup on this Mac.
    @Published var selected: String = UserDefaults.standard.string(forKey: "localCleanupModel") ?? CleanupModel.all[0].id {
        didSet {
            UserDefaults.standard.set(selected, forKey: "localCleanupModel")
            if oldValue != selected { stopServer() }
        }
    }

    static let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Echo/Models/Cleanup", isDirectory: true)

    private var downloads: [String: URLSessionDownloadTask] = [:]
    private var observations: [String: NSKeyValueObservation] = [:]
    private var process: Process?
    private var port: Int = 0
    private var startTask: Task<Void, Error>?

    private init() {
        for model in CleanupModel.all {
            adoptFromWisprBlow(model)
            files[model.id] = FileManager.default.fileExists(atPath: path(model).path) ? .downloaded : .notDownloaded
        }
    }

    /// Wispr Blow downloads the same Qwen files. If one is there, clone it (APFS copy-on-write,
    /// so it takes no extra space) instead of downloading it again.
    private func adoptFromWisprBlow(_ model: CleanupModel) {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: path(model).path) else { return }
        let source = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.wisprblow.app/models/\(model.file)")
        guard fm.fileExists(atPath: source.path) else { return }
        try? fm.createDirectory(at: Self.directory, withIntermediateDirectories: true)
        if (try? fm.copyItem(at: source, to: path(model))) != nil {
            Log.app.notice("Reused \(model.file, privacy: .public) from Wispr Blow")
        }
    }

    func path(_ model: CleanupModel) -> URL { Self.directory.appendingPathComponent(model.file) }

    func isDownloaded(_ model: CleanupModel) -> Bool { files[model.id] == .downloaded }

    var selectedModel: CleanupModel { CleanupModel.find(selected) }

    /// Ready to clean: the selected model is on disk and llama.cpp is installed.
    var isUsable: Bool { isDownloaded(selectedModel) && Self.serverBinary != nil }

    // MARK: llama.cpp

    /// `llama-server` from inside Echo.app if bundled, else from Homebrew (`brew install llama.cpp`).
    static var serverBinary: URL? {
        let candidates = [
            Bundle.main.resourceURL?.appendingPathComponent("llama/llama-server").path,
            "/opt/homebrew/bin/llama-server",
            "/usr/local/bin/llama-server",
        ].compactMap { $0 }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    // MARK: Download

    func download(_ model: CleanupModel) {
        guard downloads[model.id] == nil else { return }
        try? FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
        files[model.id] = .downloading(0)
        let destination = path(model)
        let task = URLSession.shared.downloadTask(with: model.url) { [weak self] temp, response, error in
            // The temporary file disappears when this handler returns, so move it first.
            var moved: URL?
            if let temp, (response as? HTTPURLResponse)?.statusCode == 200 {
                let staging = destination.appendingPathExtension("part")
                try? FileManager.default.removeItem(at: staging)
                if (try? FileManager.default.moveItem(at: temp, to: staging)) != nil { moved = staging }
            }
            let failure = error?.localizedDescription
                ?? (moved == nil ? "Download failed (HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0))" : nil)
            Task { @MainActor in self?.finishDownload(model, staged: moved, failure: failure) }
        }
        observations[model.id] = task.progress.observe(\.fractionCompleted) { progress, _ in
            let fraction = progress.fractionCompleted
            Task { @MainActor in
                if case .downloading = LocalCleanup.shared.files[model.id] {
                    LocalCleanup.shared.files[model.id] = .downloading(fraction)
                }
            }
        }
        downloads[model.id] = task
        task.resume()
    }

    func cancelDownload(_ model: CleanupModel) {
        downloads[model.id]?.cancel()
    }

    private func finishDownload(_ model: CleanupModel, staged: URL?, failure: String?) {
        downloads[model.id] = nil
        observations[model.id] = nil
        guard let staged else {
            files[model.id] = failure?.contains("cancelled") == true ? .notDownloaded : .failed(failure ?? "Download failed")
            return
        }
        files[model.id] = .verifying
        let expected = model.sha256, destination = path(model)
        Task.detached(priority: .utility) {
            let ok = Self.sha256(of: staged) == expected
            if ok {
                try? FileManager.default.removeItem(at: destination)
                try? FileManager.default.moveItem(at: staged, to: destination)
            } else {
                try? FileManager.default.removeItem(at: staged)
            }
            await MainActor.run {
                LocalCleanup.shared.files[model.id] = ok ? .downloaded : .failed("The download was damaged. Try again")
                if ok { Log.app.notice("Cleanup model \(model.id, privacy: .public) downloaded") }
            }
        }
    }

    nonisolated private static func sha256(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try? handle.read(upToCount: 8 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    func delete(_ model: CleanupModel) {
        if model.id == selected { stopServer() }
        try? FileManager.default.removeItem(at: path(model))
        files[model.id] = .notDownloaded
    }

    // MARK: Server

    /// Starts llama-server for the selected model if it isn't running. Safe to call repeatedly.
    @discardableResult
    func prepare() -> Task<Void, Error>? {
        if server == .ready, process?.isRunning == true { return nil }
        if let startTask { return startTask }
        guard let binary = Self.serverBinary else {
            server = .failed("llama.cpp isn't installed")
            return nil
        }
        let model = selectedModel
        guard isDownloaded(model) else { return nil }

        server = .starting
        port = Int.random(in: 49_200...49_900)
        let process = Process()
        process.executableURL = binary
        process.arguments = [
            "-m", path(model).path, "--host", "127.0.0.1", "--port", "\(port)",
            "-c", "4096", "-ngl", "99", "-np", "1", "--reasoning", "off", "--no-webui", "--log-disable",
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { _ in
            Task { @MainActor in
                if LocalCleanup.shared.process === process {
                    LocalCleanup.shared.process = nil
                    if LocalCleanup.shared.server != .stopped { LocalCleanup.shared.server = .stopped }
                }
            }
        }
        do {
            try process.run()
        } catch {
            server = .failed("Couldn't start llama.cpp: \(error.localizedDescription)")
            return nil
        }
        self.process = process
        let port = port
        let task = Task<Void, Error> {
            defer { Task { @MainActor in LocalCleanup.shared.startTask = nil } }
            let health = URL(string: "http://127.0.0.1:\(port)/health")!
            for _ in 0..<240 { // up to 60 s for the first load
                if let (_, response) = try? await URLSession.shared.data(from: health),
                   (response as? HTTPURLResponse)?.statusCode == 200 {
                    await MainActor.run { LocalCleanup.shared.server = .ready }
                    Log.app.notice("Local cleanup ready on port \(port)")
                    return
                }
                try await Task.sleep(nanoseconds: 250_000_000)
                if await MainActor.run(body: { LocalCleanup.shared.process?.isRunning != true }) { break }
            }
            await MainActor.run { LocalCleanup.shared.server = .failed("The model didn't start") }
            throw EchoError.localCleanupUnavailable
        }
        startTask = task
        return task
    }

    func stopServer() {
        startTask?.cancel()
        startTask = nil
        process?.terminate()
        process = nil
        server = .stopped
    }

    /// Base URL of a running server, starting it first if needed.
    func endpoint() async throws -> URL {
        if server != .ready || process?.isRunning != true {
            guard let task = prepare() else {
                if server == .ready, process?.isRunning == true { return URL(string: "http://127.0.0.1:\(port)")! }
                throw EchoError.localCleanupUnavailable
            }
            try await task.value
        }
        return URL(string: "http://127.0.0.1:\(port)")!
    }
}

/// Cleanup with the local model, through llama-server's OpenAI-compatible chat endpoint.
struct LocalPolisher: TextProcessor {
    func process(_ text: String, pass: TextPass) async throws -> String {
        guard let system = Prompts.textPass(pass) else { return text }
        let base = try await LocalCleanup.shared.endpoint()
        var request = URLRequest(url: base.appendingPathComponent("v1/chat/completions"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.timeoutInterval = 30
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": "<dictation>\n\(text)\n</dictation>"],
            ],
            "temperature": 0,
            "max_tokens": max(256, text.count * 2),
            "chat_template_kwargs": ["enable_thinking": false],
        ] as [String: Any])

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw EchoError.http(status, String(decoding: data, as: UTF8.self)) }
        struct Reply: Decodable {
            struct Choice: Decodable { struct Message: Decodable { let content: String? }; let message: Message }
            let choices: [Choice]
        }
        var output = try JSONDecoder().decode(Reply.self, from: data).choices.first?.message.content ?? ""
        // Small models sometimes echo the wrapper tags or leave an empty think block.
        for tag in ["<dictation>", "</dictation>", "<think>", "</think>"] {
            output = output.replacingOccurrences(of: tag, with: "")
        }
        output = output.trimmingCharacters(in: .whitespacesAndNewlines)
        // Guard against the model answering instead of cleaning: a real cleanup is never much longer.
        if output.isEmpty || output.count > text.count * 2 + 40 { return text }
        return output
    }
}
