import AVFoundation
import FluidAudio

/// NVIDIA's Parakeet Unified English (0.6B) on the Neural Engine, via FluidAudio. English only;
/// fewer mistakes than Apple's model on accented and noisy speech. The model (about 0.7 GB)
/// downloads once on first use. Licensed by NVIDIA Corporation under the NVIDIA Open Model License.
@MainActor
final class Parakeet: ObservableObject {
    static let shared = Parakeet()

    enum Status: Equatable {
        case notDownloaded
        case downloading(Double)
        case downloaded // on disk, loads when Parakeet is the engine
        case loading // compiling for this Mac on first load
        case ready
        case failed(String)
    }

    @Published private(set) var status: Status

    private var manager: UnifiedAsrManager?
    private var preparing: Task<UnifiedAsrManager, Error>?

    static let modelsDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Echo/Models/FluidAudio", isDirectory: true)

    /// Set once a download has completed and loaded, so the UI can say "Downloaded".
    private var downloaded: Bool {
        get { UserDefaults.standard.bool(forKey: "parakeetDownloaded") }
        set { UserDefaults.standard.set(newValue, forKey: "parakeetDownloaded") }
    }

    /// Downloaded and loaded before, or the model files are already in Echo's folder.
    var isDownloaded: Bool {
        downloaded || FileManager.default.fileExists(
            atPath: Self.modelsDirectory.appendingPathComponent("parakeet-unified-en-0.6b/parakeet_unified_encoder_int8.mlmodelc").path)
    }

    private init() {
        status = .notDownloaded
        if isDownloaded { status = .downloaded }
    }

    /// Downloads the model if needed and loads it. Safe to call repeatedly.
    @discardableResult
    func prepare() -> Task<UnifiedAsrManager, Error> {
        if let preparing { return preparing }
        status = isDownloaded ? .loading : .downloading(0)
        let task = Task<UnifiedAsrManager, Error> {
            let started = Date()
            let manager = UnifiedAsrManager()
            try await manager.loadModels(to: Self.modelsDirectory) { progress in
                Task { @MainActor in
                    if case .downloading = progress.phase {
                        Parakeet.shared.status = .downloading(progress.fractionCompleted)
                    } else if case .compiling = progress.phase {
                        Parakeet.shared.status = .loading
                    }
                }
            }
            Log.app.notice("Parakeet ready in \(Int(Date().timeIntervalSince(started)))s")
            return manager
        }
        preparing = task
        Task {
            do {
                manager = try await task.value
                downloaded = true
                status = .ready
            } catch {
                preparing = nil
                Log.app.error("Parakeet failed: \(error.localizedDescription, privacy: .public)")
                status = .failed(error.localizedDescription)
            }
        }
        return task
    }

    func transcribe(_ audioURL: URL) async throws -> String {
        let manager: UnifiedAsrManager
        if let loaded = self.manager {
            manager = loaded
        } else {
            manager = try await prepare().value
        }
        let samples = try Self.samples(from: audioURL)
        return try await manager.transcribe(samples).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func deleteModel() {
        preparing?.cancel()
        preparing = nil
        manager = nil
        downloaded = false
        try? FileManager.default.removeItem(at: Self.modelsDirectory)
        status = .notDownloaded
    }

    /// Echo records 16 kHz mono WAV, exactly what Parakeet expects.
    private static func samples(from url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else {
            return []
        }
        try file.read(into: buffer)
        guard let channel = buffer.floatChannelData?[0] else { return [] }
        return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }
}

/// `TranscriptionEngine` wrapper: transcribes the finished recording (about 130× real time).
struct ParakeetEngine: TranscriptionEngine {
    func makeSession() -> DictationSession {
        FileSession { url in try await Parakeet.shared.transcribe(url) }
    }
}
