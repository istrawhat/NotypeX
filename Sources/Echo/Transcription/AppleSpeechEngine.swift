import AVFoundation
import Speech

/// Free, private, offline transcription using Apple's SpeechAnalyzer (macOS 26+), on the Neural Engine.
struct AppleSpeechEngine: TranscriptionEngine {
    let locale: Locale
    /// Vocabulary terms to favor.
    var contextualStrings: [String] = []

    func makeSession() -> DictationSession {
        AppleStreamingSession(locale: locale, contextualStrings: contextualStrings)
    }

    /// Downloads the language model if needed and loads it into memory, so the first
    /// dictation doesn't pay the startup cost. The model then stays loaded for the app's lifetime.
    static func prewarm(locale requested: Locale) async {
        do {
            guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: requested) else { return }
            let transcriber = AppleStreamingSession.makeTranscriber(locale)
            try await AppleStreamingSession.ensureAssets(transcriber)
            let analyzer = SpeechAnalyzer(modules: [transcriber], options: AppleStreamingSession.options)
            if let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) {
                try await analyzer.prepareToAnalyze(in: format)
            }
            await analyzer.cancelAndFinishNow()
            Log.app.notice("Prewarmed speech model \(locale.identifier, privacy: .public)")
        } catch {
            Log.app.error("Prewarm failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

/// Streams audio into SpeechAnalyzer while you talk, so on release only the last moment of
/// speech is left to process. Volatile (in-progress) results drive the live preview.
final class AppleStreamingSession: DictationSession {
    var onPartial: ((String) -> Void)?

    static let options = SpeechAnalyzer.Options(priority: .userInitiated, modelRetention: .processLifetime)

    static func makeTranscriber(_ locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [])
    }

    static func ensureAssets(_ transcriber: SpeechTranscriber) async throws {
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
    }

    private let input: AsyncStream<AnalyzerInput>.Continuation
    private let lock = NSLock()
    // Audio that arrives before the analyzer has told us its format waits here.
    private var pending: [AVAudioPCMBuffer] = []
    private var targetFormat: AVAudioFormat?
    private var converter: AVAudioConverter?
    private var pipeline: Task<(SpeechAnalyzer, Task<String, Error>), Error>!

    init(locale requested: Locale, contextualStrings: [String] = []) {
        let (stream, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        input = continuation
        pipeline = Task { [weak self] in
            guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: requested) else {
                throw EchoError.unsupportedLanguage(requested.identifier)
            }
            let transcriber = Self.makeTranscriber(locale)
            try await Self.ensureAssets(transcriber)
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
                throw EchoError.unsupportedLanguage(locale.identifier)
            }
            self?.setTargetFormat(format)

            let analyzer = SpeechAnalyzer(modules: [transcriber], options: Self.options)
            if !contextualStrings.isEmpty {
                let context = AnalysisContext()
                context.contextualStrings[.general] = contextualStrings
                try? await analyzer.setContext(context)
            }
            let results = Task<String, Error> { [weak self] in
                var finalized = ""
                for try await result in transcriber.results {
                    let text = String(result.text.characters)
                    if result.isFinal { finalized += text }
                    let preview = result.isFinal ? finalized : finalized + text
                    DispatchQueue.main.async { self?.onPartial?(preview) }
                }
                return finalized
            }
            try await analyzer.start(inputSequence: stream)
            return (analyzer, results)
        }
    }

    func feed(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        if targetFormat == nil {
            pending.append(buffer)
        } else {
            yield(buffer)
        }
    }

    func finish(recording: URL) async throws -> String {
        input.finish()
        let (analyzer, results) = try await pipeline.value
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        return try await results.value
    }

    func cancel() {
        input.finish()
        Task {
            if let (analyzer, _) = try? await pipeline.value { await analyzer.cancelAndFinishNow() }
        }
    }

    private func setTargetFormat(_ format: AVAudioFormat) {
        lock.lock()
        defer { lock.unlock() }
        targetFormat = format
        converter = AVAudioConverter(from: AudioRecorder.format, to: format)
        pending.forEach(yield)
        pending.removeAll()
    }

    /// Converts to the analyzer's format and hands the buffer over. Caller holds `lock`.
    private func yield(_ buffer: AVAudioPCMBuffer) {
        guard let targetFormat else { return }
        guard buffer.format != targetFormat, let converter else {
            input.yield(AnalyzerInput(buffer: buffer))
            return
        }
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let converted = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }
        var consumed = false
        converter.convert(to: converted, error: nil) { _, status in
            if consumed { status.pointee = .noDataNow; return nil }
            consumed = true
            status.pointee = .haveData
            return buffer
        }
        if converted.frameLength > 0 { input.yield(AnalyzerInput(buffer: converted)) }
    }
}
