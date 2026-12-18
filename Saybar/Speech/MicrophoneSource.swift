import AVFAudio
import Speech

/// Live audio from the default input device. The tap runs on an audio thread, so this type is
/// not tied to the main actor; its state is guarded by a lock.
nonisolated final class MicrophoneSource: AudioSource, @unchecked Sendable {
    private static let bufferSize: AVAudioFrameCount = 1024

    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var audioContinuation: AsyncStream<AnalyzerInput>.Continuation?
    private var levelContinuation: AsyncStream<Float>.Continuation?

    func start(convertingTo format: AVAudioFormat) throws -> AudioStreams {
        stop()
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else { throw AudioSourceError.noInputDevice }
        guard let converter = AVAudioConverter(from: inputFormat, to: format) else { throw AudioSourceError.unsupportedFormat }

        let (audio, audioContinuation) = AsyncStream<AnalyzerInput>.makeStream()
        let (levels, levelContinuation) = AsyncStream<Float>.makeStream(bufferingPolicy: .bufferingNewest(8))

        input.installTap(onBus: 0, bufferSize: Self.bufferSize, format: inputFormat) { buffer, _ in
            levelContinuation.yield(AudioLevel.level(of: buffer))
            if let converted = AudioConversion.convert(buffer, with: converter, to: format) {
                audioContinuation.yield(AnalyzerInput(buffer: converted))
            }
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            audioContinuation.finish()
            levelContinuation.finish()
            throw AudioSourceError.cannotStart(error)
        }

        lock.withLock {
            self.audioContinuation = audioContinuation
            self.levelContinuation = levelContinuation
        }
        return AudioStreams(audio: audio, levels: levels)
    }

    func stop() {
        let continuations = lock.withLock {
            defer {
                audioContinuation = nil
                levelContinuation = nil
            }
            return (audioContinuation, levelContinuation)
        }
        engine.inputNode.removeTap(onBus: 0)
        if engine.isRunning {
            engine.stop()
        }
        continuations.0?.finish()
        continuations.1?.finish()
    }
}
