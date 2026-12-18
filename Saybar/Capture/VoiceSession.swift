import Foundation
import Speech

/// One recording: audio from a source into a live transcriber. Starting is asynchronous;
/// finishing or cancelling before it has fully started is safe.
final class VoiceSession {
    let startedAt = Date.now

    private let source: AudioSource
    private let transcriber: SpeechTranscriber
    private let live: LiveTranscriber
    private var startTask: Task<Bool, Never>?
    private var levelTask: Task<Void, Never>?
    private var isStopped = false

    var onLevel: ((Float) -> Void)?
    var onFailure: ((Error) -> Void)?
    var onTranscript: ((TranscriptAssembler) -> Void)? {
        get { live.onChange }
        set { live.onChange = newValue }
    }

    private let contextualWords: [String]

    init(source: AudioSource, transcriber: SpeechTranscriber, contextualWords: [String] = []) {
        self.source = source
        self.transcriber = transcriber
        self.contextualWords = contextualWords
        live = LiveTranscriber(transcriber: transcriber)
    }

    func start() {
        startTask = Task { [weak self] in
            await self?.run() ?? false
        }
    }

    /// Releases the microphone at once, so a new recording can start while this one finishes.
    func stopAudio() {
        isStopped = true
        source.stop()
    }

    /// Finalises the remaining words and returns the text.
    func finish() async -> String {
        stopAudio()
        _ = await startTask?.value
        levelTask?.cancel()
        return await live.finish()
    }

    func cancel() async {
        stopAudio()
        _ = await startTask?.value
        levelTask?.cancel()
        await live.cancel()
    }

    private func run() async -> Bool {
        guard let format = await LiveTranscriber.audioFormat(for: transcriber) else {
            onFailure?(AudioSourceError.unsupportedFormat)
            return false
        }
        guard !isStopped else { return false }

        let streams: AudioStreams
        do {
            streams = try source.start(convertingTo: format)
        } catch {
            onFailure?(error)
            return false
        }
        levelTask = Task { [weak self] in
            for await level in streams.levels {
                self?.onLevel?(level)
            }
        }
        do {
            try await live.start(input: streams.audio, format: format, contextualWords: contextualWords)
            return true
        } catch {
            source.stop()
            onFailure?(error)
            return false
        }
    }
}
