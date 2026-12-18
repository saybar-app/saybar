import Foundation
import Observation

/// What the voice capture pill shows.
@Observable
final class CapturePillModel {
    enum Mode: Equatable {
        /// Recording. `holdToTalk` picks the hint: release, or pause, to save.
        case listening(holdToTalk: Bool)
        /// The speech model is still downloading.
        case preparing
    }

    var mode: Mode = .listening(holdToTalk: true)
    var isVisible = false
    /// The pill's centre in its panel (top-left coordinates). Nil when it's drawn on its own,
    /// as in snapshots.
    var centre: CGPoint?
    /// The menu-bar icon's centre in the panel, and its size against the pill's: the pill grows
    /// out of it and collapses back into it. Nil when there's no icon to use.
    var source: CGPoint?
    var sourceScale = CGSize(width: 1, height: 1)
    var transcript = TranscriptAssembler()
    /// Shown in place of the hint once a tap-mode recording runs long.
    var elapsedSeconds: Int?
    private(set) var levels = [Float](repeating: 0, count: Tokens.Metrics.waveformBarCount)

    @ObservationIgnored private var pendingLevel: Float = 0
    @ObservationIgnored private var lastPush = Date.distantPast

    func reset(_ mode: Mode) {
        self.mode = mode
        transcript = TranscriptAssembler()
        elapsedSeconds = nil
        levels = [Float](repeating: 0, count: Tokens.Metrics.waveformBarCount)
        pendingLevel = 0
    }

    /// Audio arrives many times a second; the waveform steps at a calmer, fixed rate and shows
    /// the loudest level since its last step.
    func push(level: Float) {
        pendingLevel = max(pendingLevel, level)
        let now = Date.now
        guard now.timeIntervalSince(lastPush) >= Tokens.Timing.waveformStep else { return }
        levels.removeFirst()
        levels.append(pendingLevel)
        pendingLevel = 0
        lastPush = now
    }
}
