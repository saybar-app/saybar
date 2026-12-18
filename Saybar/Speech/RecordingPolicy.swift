import Foundation

/// When a recording counts, and when it ends by itself.
nonisolated enum RecordingPolicy {
    /// In tap mode, this long with no new words ends the note.
    static let silenceTimeout: TimeInterval = 2
    /// A hold shorter than this was a slip of the finger; it is discarded silently.
    static let minimumHold: TimeInterval = 0.4
    /// Tap mode ends here, so music or a video can't keep a recording going for long.
    static let tapModeLimit: TimeInterval = 90
    /// Any recording ends here.
    static let maximumDuration: TimeInterval = 300
    /// Tap mode shows how long it has been recording after this.
    static let elapsedDisplayAfter: TimeInterval = 30
    /// Audio louder than this counts as someone speaking, until the first words arrive.
    static let speechLevel: Float = 0.35

    static func isAccidentalHold(duration: TimeInterval) -> Bool {
        duration < minimumHold
    }
}

/// Keeps time for one recording. Before any words are recognised, loud audio counts as speech;
/// once there are words, only new words do, so sound from a video or music in the room can't
/// keep a tap-mode recording going.
nonisolated struct RecordingClock: Sendable {
    let startedAt: Date
    let isTapMode: Bool
    private(set) var lastActivity: Date
    private(set) var hasWords = false

    init(startedAt: Date, isTapMode: Bool) {
        self.startedAt = startedAt
        self.isTapMode = isTapMode
        lastActivity = startedAt
    }

    mutating func heardAudio(level: Float, at time: Date) {
        guard !hasWords, level >= RecordingPolicy.speechLevel else { return }
        lastActivity = max(lastActivity, time)
    }

    mutating func heardWords(at time: Date) {
        hasWords = true
        lastActivity = max(lastActivity, time)
    }

    func shouldStop(at now: Date) -> Bool {
        let elapsed = now.timeIntervalSince(startedAt)
        if elapsed >= RecordingPolicy.maximumDuration { return true }
        guard isTapMode else { return false }
        if elapsed >= RecordingPolicy.tapModeLimit { return true }
        return now.timeIntervalSince(lastActivity) >= RecordingPolicy.silenceTimeout
    }

    /// Whole seconds recorded, once tap mode has run past the display point.
    func elapsedToShow(at now: Date) -> Int? {
        let elapsed = now.timeIntervalSince(startedAt)
        guard isTapMode, elapsed >= RecordingPolicy.elapsedDisplayAfter else { return nil }
        return Int(elapsed)
    }
}
