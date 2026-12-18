import Foundation
import Observation

enum ToastPosition: String, CaseIterable, Identifiable {
    case bottomRight
    case bottomLeft
    case topRight

    var id: String { rawValue }

    var isBottom: Bool { self != .topRight }
    var isLeading: Bool { self == .bottomLeft }

    var label: String {
        switch self {
        case .bottomRight: Strings.Settings.bottomRight
        case .bottomLeft: Strings.Settings.bottomLeft
        case .topRight: Strings.Settings.topRight
        }
    }
}

enum CaptureMode: String, CaseIterable, Identifiable {
    case holdToTalk
    case tapToToggle

    var id: String { rawValue }

    var label: String {
        switch self {
        case .holdToTalk: Strings.Settings.holdToTalk
        case .tapToToggle: Strings.Settings.tapToToggle
        }
    }
}

/// User preferences, backed by UserDefaults.
@Observable
final class Preferences {
    @ObservationIgnored private let defaults: UserDefaults

    var toastPosition: ToastPosition {
        didSet { defaults.set(toastPosition.rawValue, forKey: Keys.toastPosition) }
    }

    var toastDuration: TimeInterval {
        didSet { defaults.set(toastDuration, forKey: Keys.toastDuration) }
    }

    var soundEnabled: Bool {
        didSet { defaults.set(soundEnabled, forKey: Keys.soundEnabled) }
    }

    var captureMode: CaptureMode {
        didSet { defaults.set(captureMode.rawValue, forKey: Keys.captureMode) }
    }

    /// The three global shortcuts; a missing one uses its default.
    var shortcuts: [ShortcutAction: KeyCombo] {
        didSet {
            let stored = Dictionary(uniqueKeysWithValues: shortcuts.map { ($0.key.rawValue, $0.value) })
            defaults.set(try? JSONEncoder().encode(stored), forKey: Keys.shortcuts)
        }
    }

    var showsMenuBarIcon: Bool {
        didSet {
            defaults.set(showsMenuBarIcon, forKey: Keys.showsMenuBarIcon)
            onMenuBarIconChange?(showsMenuBarIcon)
        }
    }

    /// Set once the welcome window has been finished or closed.
    var hasSeenWelcome: Bool {
        didSet { defaults.set(hasSeenWelcome, forKey: Keys.hasSeenWelcome) }
    }

    @ObservationIgnored var onMenuBarIconChange: ((Bool) -> Void)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        toastPosition = defaults.string(forKey: Keys.toastPosition).flatMap(ToastPosition.init(rawValue:)) ?? .bottomRight
        let storedDuration = defaults.double(forKey: Keys.toastDuration)
        toastDuration = Tokens.Timing.toastDurations.contains(storedDuration) ? storedDuration : Tokens.Timing.defaultToastDuration
        soundEnabled = defaults.object(forKey: Keys.soundEnabled) as? Bool ?? true
        captureMode = defaults.string(forKey: Keys.captureMode).flatMap(CaptureMode.init(rawValue:)) ?? .holdToTalk
        let stored = defaults.data(forKey: Keys.shortcuts).flatMap { try? JSONDecoder().decode([String: KeyCombo].self, from: $0) } ?? [:]
        shortcuts = Dictionary(uniqueKeysWithValues: ShortcutAction.allCases.map { action in
            (action, stored[action.rawValue] ?? action.defaultCombo)
        })
        showsMenuBarIcon = defaults.object(forKey: Keys.showsMenuBarIcon) as? Bool ?? true
        hasSeenWelcome = defaults.bool(forKey: Keys.hasSeenWelcome)
    }

    private enum Keys {
        static let toastPosition = "toastPosition"
        static let toastDuration = "toastDuration"
        static let soundEnabled = "soundEnabled"
        static let captureMode = "captureMode"
        static let shortcuts = "shortcuts"
        static let showsMenuBarIcon = "showsMenuBarIcon"
        static let hasSeenWelcome = "hasSeenWelcome"
    }
}
