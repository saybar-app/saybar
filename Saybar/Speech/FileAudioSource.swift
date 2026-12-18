#if DEBUG
import AVFAudio
import Speech

/// Debug builds only: plays an audio file into the transcriber at real-time pace, as if spoken,
/// so the speech pipeline can be checked without a microphone.
nonisolated final class FileAudioSource: AudioSource, @unchecked Sendable {
    private static let chunk: AVAudioFrameCount = 1024

    private let url: URL
    private let lock = NSLock()
    private var task: Task<Void, Never>?
    private var audioContinuation: AsyncStream<AnalyzerInput>.Continuation?
    private var levelContinuation: AsyncStream<Float>.Continuation?

    /// Called when the whole file has been played.
    let onEnd: @Sendable () -> Void

    init(url: URL, onEnd: @escaping @Sendable () -> Void) {
        self.url = url
        self.onEnd = onEnd
    }

    func start(convertingTo format: AVAudioFormat) throws -> AudioStreams {
        let file = try AVAudioFile(forReading: url)
        let sourceFormat = file.processingFormat
        guard let converter = AVAudioConverter(from: sourceFormat, to: format) else { throw AudioSourceError.unsupportedFormat }
        let (audio, audioContinuation) = AsyncStream<AnalyzerInput>.makeStream()
        let (levels, levelContinuation) = AsyncStream<Float>.makeStream(bufferingPolicy: .bufferingNewest(8))
        lock.withLock {
            self.audioContinuation = audioContinuation
            self.levelContinuation = levelContinuation
        }

        let onEnd = onEnd
        let seconds = Double(Self.chunk) / sourceFormat.sampleRate
        task = Task.detached {
            while !Task.isCancelled, let buffer = AVAudioPCMBuffer(pcmFormat: sourceFormat, frameCapacity: Self.chunk) {
                do {
                    try file.read(into: buffer, frameCount: Self.chunk)
                } catch {
                    break
                }
                if buffer.frameLength == 0 { break }
                levelContinuation.yield(AudioLevel.level(of: buffer))
                if let converted = AudioConversion.convert(buffer, with: converter, to: format) {
                    audioContinuation.yield(AnalyzerInput(buffer: converted))
                }
                try? await Task.sleep(for: .seconds(seconds))
            }
            if !Task.isCancelled { onEnd() }
        }
        return AudioStreams(audio: audio, levels: levels)
    }

    func stop() {
        task?.cancel()
        let continuations = lock.withLock {
            defer {
                audioContinuation = nil
                levelContinuation = nil
            }
            return (audioContinuation, levelContinuation)
        }
        continuations.0?.finish()
        continuations.1?.finish()
    }
}
#endif
