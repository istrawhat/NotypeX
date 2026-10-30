import AVFoundation

/// One push-to-talk utterance. Audio is fed live while the key is held; `finish` returns the
/// final text after release. Streaming engines do most of the work before `finish` is called.
protocol DictationSession: AnyObject {
    /// Live preview text, delivered on the main thread (streaming engines only).
    var onPartial: ((String) -> Void)? { get set }
    /// Called on the audio thread with 16 kHz mono buffers (`AudioRecorder.format`).
    func feed(_ buffer: AVAudioPCMBuffer)
    func finish(recording: URL) async throws -> String
    func cancel()
}

/// Any speech-to-text backend. Add new ones (WhisperKit, Deepgram, …) by conforming to this.
protocol TranscriptionEngine {
    func makeSession() -> DictationSession
}

/// Adapter for engines that transcribe the finished recording in one request (cloud APIs).
final class FileSession: DictationSession {
    var onPartial: ((String) -> Void)?
    private let transcribe: (URL) async throws -> String

    init(_ transcribe: @escaping (URL) async throws -> String) {
        self.transcribe = transcribe
    }

    func feed(_ buffer: AVAudioPCMBuffer) {}
    func finish(recording: URL) async throws -> String { try await transcribe(recording) }
    func cancel() {}
}
