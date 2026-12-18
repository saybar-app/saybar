import Foundation

/// A toast's lifetime: counts down while running, holds still while paused (on hover, for example).
nonisolated struct ToastTimer: Equatable, Sendable {
    let duration: TimeInterval
    private(set) var elapsedBeforeCurrentRun: TimeInterval = 0
    private(set) var runningSince: Date?

    init(duration: TimeInterval, start: Date) {
        self.duration = duration
        runningSince = start
    }

    var isPaused: Bool { runningSince == nil }

    func elapsed(at now: Date) -> TimeInterval {
        let current = runningSince.map { max(0, now.timeIntervalSince($0)) } ?? 0
        return elapsedBeforeCurrentRun + current
    }

    func remaining(at now: Date) -> TimeInterval {
        max(0, duration - elapsed(at: now))
    }

    /// 1 when the toast appears, 0 when it is due to leave.
    func fractionRemaining(at now: Date) -> Double {
        guard duration > 0 else { return 0 }
        return remaining(at: now) / duration
    }

    func isExpired(at now: Date) -> Bool {
        remaining(at: now) <= 0
    }

    mutating func pause(at now: Date) {
        guard let start = runningSince else { return }
        elapsedBeforeCurrentRun += max(0, now.timeIntervalSince(start))
        runningSince = nil
    }

    mutating func resume(at now: Date) {
        guard runningSince == nil else { return }
        runningSince = now
    }
}
