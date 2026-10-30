import AppKit
import Foundation
import WhisperKit

/// Whisper models offered in Settings (CoreML builds from huggingface.co/argmaxinc/whisperkit-coreml).
enum WhisperModel: String, CaseIterable, Identifiable {
    case largeV3 = "openai_whisper-large-v3_947MB"
    case turbo = "openai_whisper-large-v3-v20240930_626MB"
    case small = "openai_whisper-small_216MB"
    var id: String { rawValue }

    var label: String {
        switch self {
        case .largeV3: "Large v3 · most accurate (947 MB)"
        case .turbo: "Large v3 Turbo · recommended (626 MB)"
        case .small: "Small · fastest, weaker (216 MB)"
        }
    }
}

/// Runs Whisper locally on the Neural Engine via WhisperKit: downloads the model once, keeps it
/// loaded, and transcribes finished recordings. Offline and private; writes বাংলা script directly.
@MainActor
final class LocalWhisper: ObservableObject {
    static let shared = LocalWhisper()

    enum Status: Equatable {
        case notDownloaded
        case downloading(Double)
        case downloaded // on disk, loads on first use
        case loading // the first load compiles the model for this Mac and can take a few minutes
        case ready
        case failed(String)
    }

    @Published private(set) var status: Status = .notDownloaded

    @Published var model: WhisperModel = WhisperModel(rawValue: UserDefaults.standard.string(forKey: "whisperModel") ?? "")
        ?? .turbo {
        didSet {
            guard model != oldValue else { return }
            UserDefaults.standard.set(model.rawValue, forKey: "whisperModel")
            customFolder = nil
            unload()
            if isDownloaded { load() }
        }
    }

    /// A model folder the user picked themselves instead of downloading in the app.
    @Published private(set) var customFolder: URL? = UserDefaults.standard.url(forKey: "whisperCustomFolder") {
        didSet { UserDefaults.standard.set(customFolder, forKey: "whisperCustomFolder") }
    }

    private var kit: WhisperKit?
    private var loading: Task<WhisperKit, Error>?

    static let modelsBase = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Echo/Models")

    private init() {
        status = isDownloaded ? .downloaded : .notDownloaded
    }

    var modelFolder: URL {
        customFolder ?? Self.modelsBase.appendingPathComponent("models/argmaxinc/whisperkit-coreml/\(model.rawValue)")
    }

    var isDownloaded: Bool { Self.isModelFolder(modelFolder) }

    var displayName: String { customFolder?.lastPathComponent ?? model.label }

    static func isModelFolder(_ url: URL) -> Bool {
        let fm = FileManager.default
        return ["AudioEncoder.mlmodelc", "TextDecoder.mlmodelc", "MelSpectrogram.mlmodelc"]
            .allSatisfy { fm.fileExists(atPath: url.appendingPathComponent($0).path) }
    }

    // MARK: Download / load

    func download() {
        guard !isDownloaded else { load(); return }
        status = .downloading(0)
        let variant = model.rawValue
        Task {
            do {
                _ = try await WhisperKit.download(variant: variant, downloadBase: Self.modelsBase) { progress in
                    let fraction = progress.fractionCompleted
                    Task { @MainActor in
                        if case .downloading = LocalWhisper.shared.status {
                            LocalWhisper.shared.status = .downloading(fraction)
                        }
                    }
                }
                Log.app.notice("Downloaded Whisper model \(variant, privacy: .public)")
                load()
            } catch {
                Log.app.error("Whisper download failed: \(error.localizedDescription, privacy: .public)")
                status = .failed("Download failed: \(error.localizedDescription)")
            }
        }
    }

    /// Loads the model into memory if it's on disk. Safe to call repeatedly.
    @discardableResult
    func load() -> Task<WhisperKit, Error>? {
        if let loading { return loading }
        guard isDownloaded else { status = .notDownloaded; return nil }
        status = .loading
        let folder = modelFolder.path
        let task = Task<WhisperKit, Error> {
            let started = Date()
            let kit = try await WhisperKit(WhisperKitConfig(modelFolder: folder, verbose: false, prewarm: false, load: true, download: false))
            Log.app.notice("Loaded Whisper in \(Int(Date().timeIntervalSince(started)))s")
            return kit
        }
        loading = task
        Task {
            do {
                kit = try await task.value
                status = .ready
            } catch {
                loading = nil
                status = .failed("Couldn't load model: \(error.localizedDescription)")
            }
        }
        return task
    }

    func unload() {
        loading?.cancel()
        loading = nil
        kit = nil
        status = isDownloaded ? .downloaded : .notDownloaded
    }

    /// Lets the user point at a WhisperKit model folder they downloaded themselves.
    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Choose a WhisperKit CoreML model folder (it contains AudioEncoder.mlmodelc)"
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard Self.isModelFolder(url) else {
            status = .failed("That folder isn't a WhisperKit CoreML model (whisper.cpp .bin files won't work)")
            return
        }
        customFolder = url
        loading = nil
        kit = nil
        load()
    }

    func deleteDownloadedModel() {
        guard customFolder == nil else {
            customFolder = nil
            unload()
            return
        }
        loading?.cancel()
        loading = nil
        kit = nil
        try? FileManager.default.removeItem(at: modelFolder)
        status = .notDownloaded
    }

    func revealInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([modelFolder])
    }

    // MARK: Transcribe

    func transcribe(_ audioURL: URL, language: String?) async throws -> String {
        let kit: WhisperKit
        if let loaded = self.kit {
            kit = loaded
        } else if let task = load() {
            kit = try await task.value
        } else {
            throw EchoError.modelNotDownloaded
        }
        let options = DecodingOptions(
            task: .transcribe,
            language: language,
            temperature: 0,
            usePrefillPrompt: language != nil, // force the language instead of guessing (Bengali is often misread as Hindi)
            detectLanguage: language == nil,
            skipSpecialTokens: true,
            withoutTimestamps: true
        )
        let results = try await kit.transcribe(audioPath: audioURL.path, decodeOptions: options)
        return results.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// `TranscriptionEngine` wrapper. Whisper works on the finished recording, so there's no live preview.
struct LocalWhisperEngine: TranscriptionEngine {
    let language: String?

    func makeSession() -> DictationSession {
        FileSession { url in try await LocalWhisper.shared.transcribe(url, language: language) }
    }
}
