import AppKit
import os

/// The app's few sounds. All original, all under half a second.
enum SoundEffect: CaseIterable {
    case noteSaved
    case captureCancelled
    case listeningStarted
    case noteRefiled
    /// A very soft tick when the pointer reaches a hub in the graph.
    case hubHover

    var resourceName: String {
        switch self {
        case .noteSaved: "NoteSaved"
        case .captureCancelled: "CaptureCancelled"
        case .listeningStarted: "ListeningStarted"
        case .noteRefiled: "NoteRefiled"
        case .hubHover: "HubTick"
        }
    }

    /// Subtle by design: the save is the most present, cancel is softer.
    var volume: Float {
        switch self {
        case .noteSaved: 0.35
        case .captureCancelled: 0.22
        case .listeningStarted: 0.25
        case .noteRefiled: 0.25
        case .hubHover: 0.15
        }
    }
}

/// Plays sound effects when Sound is switched on in Settings.
final class SoundPlayer {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "Sound")

    private let preferences: Preferences
    private var sounds: [SoundEffect: NSSound] = [:]

    init(preferences: Preferences) {
        self.preferences = preferences
        for effect in SoundEffect.allCases {
            let url = Bundle.main.url(forResource: effect.resourceName, withExtension: "wav")
                ?? Bundle.main.url(forResource: effect.resourceName, withExtension: "wav", subdirectory: "Sounds")
            guard let url, let sound = NSSound(contentsOf: url, byReference: true) else {
                Self.log.error("Missing sound \(effect.resourceName)")
                continue
            }
            sound.volume = effect.volume
            sounds[effect] = sound
        }
    }

    func play(_ effect: SoundEffect) {
        guard preferences.soundEnabled, let sound = sounds[effect] else { return }
        if sound.isPlaying {
            sound.stop()
        }
        sound.play()
    }
}
