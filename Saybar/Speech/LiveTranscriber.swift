import AVFAudio
import Speech
import os

/// One voice note's transcription: an analyzer with a transcriber, fed from an audio stream.
/// Reports the transcript as it changes and returns the final text when finished.
final class LiveTranscriber {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "Transcriber")
    private static let resultsTimeout: Duration = .seconds(5)

    private let transcriber: SpeechTranscriber
    private let analyzer: SpeechAnalyzer
    private var resultsTask: Task<Void, Never>?
    private var isStarted = false

    private(set) var transcript = TranscriptAssembler()
    var onChange: ((TranscriptAssembler) -> Void)?

    init(transcriber: SpeechTranscriber) {
        self.transcriber = transcriber
        // `lingering` keeps the model loaded for a while, so notes in quick succession start fast.
        analyzer = SpeechAnalyzer(modules: [transcriber], options: .init(priority: .userInitiated, modelRetention: .lingering))
    }

    static func audioFormat(for transcriber: SpeechTranscriber) async -> AVAudioFormat? {
        await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
    }

    /// - Parameter contextualWords: words to recognise even if they're not in the system
    ///   vocabulary. Only the debug hook passes any: tested on 10 December 2026, giving
    ///   `SpeechTranscriber` a list of made-up product names left them misheard exactly as without.
    func start(input: AsyncStream<AnalyzerInput>, format: AVAudioFormat, contextualWords: [String] = []) async throws {
        let results = transcriber.results
        let logResults = Self.logsResults
        resultsTask = Task { [weak self] in
            do {
                for try await result in results {
                    let text = String(result.text.characters)
                    if logResults {
                        let start = result.range.start.seconds
                        let end = result.range.end.seconds
                        Self.log.info("Result \(result.isFinal ? "final" : "volatile", privacy: .public) \(start, format: .fixed(precision: 2), privacy: .public)–\(end, format: .fixed(precision: 2), privacy: .public)s: \"\(text, privacy: .public)\"")
                    }
                    self?.receive(text, isFinal: result.isFinal)
                }
            } catch {
                Self.log.error("Results ended with error: \(String(describing: error))")
            }
        }
        if !contextualWords.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings = [.general: contextualWords]
            try await analyzer.setContext(context)
        }
        try await analyzer.prepareToAnalyze(in: format)
        try await analyzer.start(inputSequence: input)
        isStarted = true
    }

    /// Call after the audio stream has ended. Finalises the remaining words and returns the text.
    func finish() async -> String {
        guard isStarted else {
            resultsTask?.cancel()
            return transcript.textToSave
        }
        do {
            try await analyzer.finalizeAndFinishThroughEndOfInput()
        } catch {
            Self.log.error("Finalising failed: \(String(describing: error))")
        }
        await waitForResults()
        if transcript.hasUnfinalisedTail {
            Self.log.error("Saved words that were never finalised: \(self.transcript.volatile.count) characters")
        }
        return transcript.textToSave
    }

    /// Set with `defaults write <bundle id> logTranscriptResults -bool YES` to log every result.
    private static var logsResults: Bool {
        UserDefaults.standard.bool(forKey: "logTranscriptResults")
    }

    func cancel() async {
        resultsTask?.cancel()
        await analyzer.cancelAndFinishNow()
    }

    private func receive(_ text: String, isFinal: Bool) {
        transcript.apply(text, isFinal: isFinal)
        onChange?(transcript)
    }

    /// The results stream ends once the analyzer finishes; never wait on it forever.
    private func waitForResults() async {
        guard let resultsTask else { return }
        let timeout = Task {
            try? await Task.sleep(for: Self.resultsTimeout)
            resultsTask.cancel()
        }
        await resultsTask.value
        timeout.cancel()
    }
}
