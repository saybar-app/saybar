#if DEBUG
import AVFAudio
import Speech
import os

/// Debug builds only: does voice processing keep sound from the speakers,
/// such as a video in another app, out of the microphone? Plays a file through a separate player,
/// the way another app would, while transcribing the microphone with voice processing off, then on.
/// Nothing is saved.
enum EchoProbe {
    struct Run: Sendable {
        let voiceProcessing: Bool
        let text: String
        let meanLevel: Float
        let peakLevel: Float
        let error: String?
    }

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "EchoProbe")

    static func run(playing url: URL, speechModel: SpeechModel) async -> [Run] {
        var runs: [Run] = []
        for voiceProcessing in [false, true] {
            runs.append(await record(playing: url, voiceProcessing: voiceProcessing, speechModel: speechModel))
            try? await Task.sleep(for: .seconds(1))
        }
        return runs
    }

    private static func record(playing url: URL, voiceProcessing: Bool, speechModel: SpeechModel) async -> Run {
        let transcriber = speechModel.makeTranscriber()
        guard let format = await LiveTranscriber.audioFormat(for: transcriber) else {
            return Run(voiceProcessing: voiceProcessing, text: "", meanLevel: 0, peakLevel: 0, error: "no audio format")
        }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        do {
            if voiceProcessing {
                try input.setVoiceProcessingEnabled(true)
                input.voiceProcessingOtherAudioDuckingConfiguration = AVAudioVoiceProcessingOtherAudioDuckingConfiguration(enableAdvancedDucking: false, duckingLevel: .min)
                // Voice processing needs the output side running too: route the input to a silent
                // mixer so both halves of the voice-processing unit are in use.
                // The input node's output format and the output node's input format must match.
                let processed = input.outputFormat(forBus: 0)
                log.info("Voice-processing input format: \(processed, privacy: .public)")
                let mixer = engine.mainMixerNode
                mixer.outputVolume = 0
                engine.connect(input, to: mixer, format: processed)
                engine.connect(mixer, to: engine.outputNode, format: processed)
            }
        } catch {
            return Run(voiceProcessing: voiceProcessing, text: "", meanLevel: 0, peakLevel: 0, error: "enable failed: \(error)")
        }

        let inputFormat = input.outputFormat(forBus: 0)
        guard let converter = AVAudioConverter(from: inputFormat, to: format) else {
            return Run(voiceProcessing: voiceProcessing, text: "", meanLevel: 0, peakLevel: 0, error: "no converter from \(inputFormat)")
        }
        let (audio, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        let levels = LevelLog()
        installTap(on: input, format: inputFormat, converter: converter, target: format, levels: levels, continuation: continuation)

        let live = LiveTranscriber(transcriber: transcriber)
        do {
            engine.prepare()
            try engine.start()
            try await live.start(input: audio, format: format)
            let player = try AVAudioPlayer(contentsOf: url)
            player.volume = 0.35
            player.play()
            try await Task.sleep(for: .seconds(player.duration + 1))
        } catch {
            engine.stop()
            continuation.finish()
            return Run(voiceProcessing: voiceProcessing, text: "", meanLevel: 0, peakLevel: 0, error: "\(error)")
        }
        input.removeTap(onBus: 0)
        engine.stop()
        continuation.finish()
        let text = await live.finish()
        let summary = levels.summary
        log.info("Voice processing \(voiceProcessing ? "on" : "off", privacy: .public): \(text, privacy: .public)")
        return Run(voiceProcessing: voiceProcessing, text: text, meanLevel: summary.mean, peakLevel: summary.peak, error: nil)
    }

    /// The tap runs on the audio thread, so it must not be created on the main actor.
    private nonisolated static func installTap(
        on input: AVAudioInputNode, format: AVAudioFormat, converter: AVAudioConverter, target: AVAudioFormat,
        levels: LevelLog, continuation: AsyncStream<AnalyzerInput>.Continuation
    ) {
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            levels.add(AudioLevel.level(of: buffer))
            if let converted = AudioConversion.convert(buffer, with: converter, to: target) {
                continuation.yield(AnalyzerInput(buffer: converted))
            }
        }
    }

    /// Levels from the audio thread.
    private nonisolated final class LevelLog: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [Float] = []

        func add(_ value: Float) {
            lock.withLock { values.append(value) }
        }

        var summary: (mean: Float, peak: Float) {
            lock.withLock {
                guard !values.isEmpty else { return (0, 0) }
                return (values.reduce(0, +) / Float(values.count), values.max() ?? 0)
            }
        }
    }
}
#endif
