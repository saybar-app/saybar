import AppKit
import Carbon.HIToolbox
import os

/// The voice capture loop. Hold the shortcut to talk and release to save, or, in tap
/// mode, press once to start and again (or pause for two seconds) to save. Escape cancels.
final class VoiceCaptureController {
    enum Trigger: Equatable {
        case hold
        case tap
    }

    private enum Phase: Equatable {
        case idle
        /// Waiting for the speech model to download.
        case preparing(Trigger)
        case recording(Trigger)
    }

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "Voice")
    private static let pollInterval: Duration = .milliseconds(250)
    private static let escapeCombos: [KeyCombo] = [
        KeyCombo(keyCode: UInt32(kVK_Escape), carbonModifiers: 0),
        KeyCombo(keyCode: UInt32(kVK_Escape), carbonModifiers: UInt32(controlKey)),
        KeyCombo(keyCode: UInt32(kVK_Escape), carbonModifiers: UInt32(optionKey)),
        KeyCombo(keyCode: UInt32(kVK_Escape), carbonModifiers: UInt32(controlKey | optionKey)),
    ]

    private let speechModel: SpeechModel
    private let preferences: Preferences
    private let hotKeys: HotKeyCenter
    private let save: (String) -> Void
    private let message: (String, ToastAction?) -> Void
    private let sounds: SoundPlayer
    private let pill: CapturePillPresenter

    /// The menu-bar icon's frame, so the pill can grow out of it.
    var menuBarIconFrame: (() -> NSRect?)? {
        get { pill.iconFrame }
        set { pill.iconFrame = newValue }
    }
    private let microphone = MicrophoneSource()

    /// Tells the menu-bar icon whether the microphone is live.
    var onRecordingChange: ((Bool) -> Void)?

    private var phase: Phase = .idle
    private var session: VoiceSession?
    private var clock: RecordingClock?
    private var trigger: Trigger = .hold
    private var watchTask: Task<Void, Never>?
    private var escapeIDs: [UInt32] = []
    private var shortcutHeld = false
    /// The user was told voice will work once the download finishes; tell them when it does.
    private var owesReadyMessage = false

    #if DEBUG
    private var debugSource: AudioSource?
    private var debugCompletion: ((String, TimeInterval) -> Void)?
    #endif

    init(
        speechModel: SpeechModel,
        preferences: Preferences,
        hotKeys: HotKeyCenter,
        sounds: SoundPlayer,
        save: @escaping (String) -> Void,
        message: @escaping (String, ToastAction?) -> Void
    ) {
        self.speechModel = speechModel
        self.preferences = preferences
        self.hotKeys = hotKeys
        self.sounds = sounds
        self.save = save
        self.message = message
        pill = CapturePillPresenter(speechModel: speechModel)
        speechModel.onStateChange = { [weak self] state in
            self?.speechModelChanged(state)
        }
    }

    // MARK: Triggers

    func shortcutPressed() {
        guard !shortcutHeld else { return }
        shortcutHeld = true
        switch phase {
        case .idle:
            begin(preferences.captureMode == .holdToTalk ? .hold : .tap)
        case .recording(.tap):
            finish()
        case .preparing(.tap):
            endPreparing(cancelled: false)
        case .recording(.hold), .preparing(.hold):
            break
        }
    }

    func shortcutReleased() {
        shortcutHeld = false
        switch phase {
        case .recording(.hold):
            finish()
        case .preparing(.hold):
            endPreparing(cancelled: false)
        default:
            break
        }
    }

    /// "New Voice Note" from the menu. A menu item can't be held, so it always uses tap mode.
    func startFromMenu() {
        switch phase {
        case .idle: begin(.tap)
        case .recording: finish()
        case .preparing: endPreparing(cancelled: false)
        }
    }

    func cancel() {
        switch phase {
        case .idle:
            return
        case .preparing:
            endPreparing(cancelled: true)
        case .recording:
            discard()
        }
        sounds.play(.captureCancelled)
    }

    // MARK: Starting

    private func begin(_ trigger: Trigger) {
        switch speechModel.state {
        case .ready:
            break
        case .unsupported:
            message(Strings.Voice.unsupported, nil)
            return
        case .unknown, .needsDownload, .downloading, .failed:
            phase = .preparing(trigger)
            speechModel.startDownload()
            pill.show(.preparing)
            registerEscape()
            return
        }

        switch MicrophoneAccess.status {
        case .granted:
            startRecording(trigger)
        case .denied:
            message(Strings.Voice.microphoneOff, openPrivacySettings)
        case .undetermined:
            Task {
                guard await MicrophoneAccess.request() else {
                    message(Strings.Voice.microphoneOff, openPrivacySettings)
                    return
                }
                // In hold mode, only start if the shortcut is still down after the system prompt.
                if phase == .idle, trigger == .tap || shortcutHeld {
                    startRecording(trigger)
                }
            }
        }
    }

    private func startRecording(_ trigger: Trigger, source: AudioSource? = nil, contextualWords: [String] = []) {
        let session = VoiceSession(source: source ?? microphone, transcriber: speechModel.makeTranscriber(), contextualWords: contextualWords)
        session.onLevel = { [weak self] level in
            self?.levelChanged(level)
        }
        session.onTranscript = { [weak self] transcript in
            self?.transcriptChanged(transcript)
        }
        session.onFailure = { [weak self, weak session] error in
            guard let self, let session, session === self.session else { return }
            Self.log.error("Voice capture failed: \(String(describing: error))")
            self.endRecordingUI()
            self.session = nil
            Task { await session.cancel() }
            self.message(Strings.Voice.couldNotStart, nil)
        }

        self.session = session
        phase = .recording(trigger)
        self.trigger = trigger
        clock = RecordingClock(startedAt: session.startedAt, isTapMode: trigger == .tap)
        sounds.play(.listeningStarted)
        pill.show(.listening(holdToTalk: trigger == .hold))
        onRecordingChange?(true)
        registerEscape()
        watch()
        session.start()
    }

    // MARK: Ending

    private func finish() {
        guard case .recording = phase, let session else { return }
        let releasedAt = Date.now
        // A hold shorter than a blink was a slip: drop it as if cancelled, without a sound.
        if trigger == .hold, RecordingPolicy.isAccidentalHold(duration: releasedAt.timeIntervalSince(session.startedAt)) {
            Self.log.info("Discarded a \(Int(releasedAt.timeIntervalSince(session.startedAt) * 1000)) ms hold")
            discard()
            return
        }
        endRecordingUI()
        session.stopAudio()
        self.session = nil

        Task {
            let text = await session.finish().trimmingCharacters(in: .whitespacesAndNewlines)
            let elapsed = Date.now.timeIntervalSince(releasedAt)
            Self.log.info("Voice note finalised \(Int(elapsed * 1000)) ms after release, \(text.count) characters")
            #if DEBUG
            // Debug runs report their result and never save into the real store.
            if let completion = debugCompletion {
                debugCompletion = nil
                completion(text, elapsed)
                return
            }
            #endif
            // Nothing recognised: discard silently.
            guard !text.isEmpty else { return }
            save(text)
        }
    }

    private func discard() {
        guard let session else { return }
        endRecordingUI()
        session.stopAudio()
        self.session = nil
        Task { await session.cancel() }
    }

    private func endRecordingUI() {
        phase = .idle
        clock = nil
        watchTask?.cancel()
        watchTask = nil
        unregisterEscape()
        pill.hide()
        onRecordingChange?(false)
    }

    private func endPreparing(cancelled: Bool) {
        phase = .idle
        unregisterEscape()
        pill.hide()
        guard !cancelled else { return }
        if speechModel.state == .failed {
            message(Strings.Voice.downloadFailed, nil)
        } else {
            owesReadyMessage = true
            message(Strings.Voice.readyLater, nil)
        }
    }

    // MARK: Updates

    private func levelChanged(_ level: Float) {
        pill.model.push(level: level)
        clock?.heardAudio(level: level, at: .now)
    }

    private func transcriptChanged(_ transcript: TranscriptAssembler) {
        guard transcript.display != pill.model.transcript.display else { return }
        pill.model.transcript = transcript
        clock?.heardWords(at: .now)
    }

    private func speechModelChanged(_ state: SpeechModel.State) {
        if case .preparing(let trigger) = phase {
            switch state {
            case .ready:
                phase = .idle
                unregisterEscape()
                if trigger == .tap || shortcutHeld {
                    begin(trigger)
                } else {
                    pill.hide()
                }
            case .failed, .unsupported:
                endPreparing(cancelled: false)
            default:
                break
            }
            return
        }
        guard owesReadyMessage else { return }
        switch state {
        case .ready:
            owesReadyMessage = false
            message(Strings.Voice.ready, nil)
        case .failed:
            owesReadyMessage = false
            message(Strings.Voice.downloadFailed, nil)
        default:
            break
        }
    }

    /// Ends a recording when its clock says so, and shows the time in tap mode past 30 seconds.
    private func watch() {
        watchTask?.cancel()
        watchTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.pollInterval)
                guard let self, !Task.isCancelled, let clock = self.clock else { return }
                let now = Date.now
                pill.model.elapsedSeconds = clock.elapsedToShow(at: now)
                if clock.shouldStop(at: now) {
                    finish()
                    return
                }
            }
        }
    }

    // MARK: Escape

    private func registerEscape() {
        guard escapeIDs.isEmpty else { return }
        escapeIDs = Self.escapeCombos.compactMap { combo in
            hotKeys.register(combo, onPress: { [weak self] in self?.cancel() })
        }
    }

    private func unregisterEscape() {
        escapeIDs.forEach(hotKeys.unregister)
        escapeIDs = []
    }

    private var openPrivacySettings: ToastAction? {
        guard let url = MicrophoneAccess.settingsURL else { return nil }
        return ToastAction(title: Strings.Voice.openSettings) {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Debug

    #if DEBUG
    /// Runs the real pipeline on an audio file, finishing when the file ends, as if released.
    /// Shows the pill with words in it, for screenshots; `nil` hides it.
    func debugShowPill(_ words: String?) -> NSWindow {
        if let words {
            pill.show(.listening(holdToTalk: true))
            var transcript = TranscriptAssembler()
            transcript.apply(words, isFinal: false)
            pill.model.transcript = transcript
        } else {
            pill.hide()
        }
        return pill.debugPanel
    }

    func debugRecord(fileURL: URL, contextualWords: [String] = [], completion: @escaping (String, TimeInterval) -> Void) {
        debugCompletion = completion
        let source = FileAudioSource(url: fileURL) { [weak self] in
            Task { @MainActor in self?.finish() }
        }
        debugSource = source
        startRecording(.hold, source: source, contextualWords: contextualWords)
    }
    #endif
}
