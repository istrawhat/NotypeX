import AVFoundation

/// Captures the default mic and writes 16 kHz mono audio to a temp WAV file —
/// the format every speech engine (Apple, Whisper, cloud APIs) accepts.
final class AudioRecorder {
    /// Called on the main thread with a 0…1 loudness value, for the HUD waveform.
    var onLevel: ((Float) -> Void)?
    /// Called on the audio thread with each converted buffer, for streaming engines.
    var onBuffer: ((AVAudioPCMBuffer) -> Void)?

    static let format = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false
    )!

    private let engine = AVAudioEngine()
    private var file: AVAudioFile?
    private var url: URL?

    private var targetFormat: AVAudioFormat { Self.format }

    func start() throws {
        let input = engine.inputNode
        let inFormat = input.outputFormat(forBus: 0)
        guard let converter = AVAudioConverter(from: inFormat, to: targetFormat) else {
            throw NSError(domain: "Echo", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unsupported mic format"])
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("echo-\(UUID().uuidString).wav")
        let file = try AVAudioFile(
            forWriting: url,
            settings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
            ],
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        self.url = url
        self.file = file

        let ratio = targetFormat.sampleRate / inFormat.sampleRate
        input.installTap(onBus: 0, bufferSize: 1024, format: inFormat) { [weak self] buffer, _ in
            guard let self else { return }
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
            guard let out = AVAudioPCMBuffer(pcmFormat: self.targetFormat, frameCapacity: capacity) else { return }

            var consumed = false
            var error: NSError?
            converter.convert(to: out, error: &error) { _, status in
                if consumed { status.pointee = .noDataNow; return nil }
                consumed = true
                status.pointee = .haveData
                return buffer
            }
            guard error == nil, out.frameLength > 0 else { return }
            try? file.write(from: out)
            self.onBuffer?(out)

            let level = Self.rms(out)
            DispatchQueue.main.async { self.onLevel?(level) }
        }

        engine.prepare()
        try engine.start()
    }

    /// Stops recording and returns the finished WAV file.
    func stop() -> URL {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        file = nil // closes the file
        return url!
    }

    private static func rms(_ buffer: AVAudioPCMBuffer) -> Float {
        guard let samples = buffer.floatChannelData?[0] else { return 0 }
        let n = Int(buffer.frameLength)
        var sum: Float = 0
        for i in 0..<n { sum += samples[i] * samples[i] }
        let rms = sqrt(sum / Float(max(n, 1)))
        return min(1, rms * 8) // rough perceptual boost for display
    }
}
