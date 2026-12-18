import Foundation
import Observation
import os

/// Registers the three global shortcuts from Preferences and re-registers them when they change.
/// Settings uses it to record a new shortcut (with the old ones paused, so pressing them doesn't
/// start a note) and to show one the system wouldn't take.
@Observable
final class ShortcutManager {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "HotKeys")

    private struct Handler {
        let press: () -> Void
        let release: (() -> Void)?
    }

    @ObservationIgnored private let center: HotKeyCenter
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private var handlers: [ShortcutAction: Handler] = [:]
    @ObservationIgnored private var registered: [ShortcutAction: UInt32] = [:]
    @ObservationIgnored private var isSuspended = false

    /// Shortcuts the system refused, for Settings to point out.
    private(set) var unavailable: Set<ShortcutAction> = []
    /// Called after the shortcuts change, so the menu can show them.
    @ObservationIgnored var onChange: (() -> Void)?

    init(center: HotKeyCenter, preferences: Preferences) {
        self.center = center
        self.preferences = preferences
    }

    func combo(for action: ShortcutAction) -> KeyCombo {
        preferences.shortcuts[action] ?? action.defaultCombo
    }

    func setHandler(for action: ShortcutAction, onPress: @escaping () -> Void, onRelease: (() -> Void)? = nil) {
        handlers[action] = Handler(press: onPress, release: onRelease)
    }

    /// Registers every shortcut that has a handler.
    func apply() {
        for id in registered.values { center.unregister(id) }
        registered = [:]
        guard !isSuspended else { return }
        var refused = Set<ShortcutAction>()
        for action in ShortcutAction.allCases {
            guard let handler = handlers[action] else { continue }
            if let id = center.register(combo(for: action), onPress: handler.press, onRelease: handler.release) {
                registered[action] = id
            } else {
                refused.insert(action)
                Self.log.error("Shortcut for \(action.rawValue, privacy: .public) is unavailable")
            }
        }
        unavailable = refused
        onChange?()
    }

    /// Tries a new shortcut. Returns why it can't be used, or nil once it's in place.
    func change(_ action: ShortcutAction, to combo: KeyCombo) -> ShortcutProblem? {
        if let problem = ShortcutRules.problem(with: combo, for: action, among: preferences.shortcuts) { return problem }
        preferences.shortcuts[action] = combo
        apply()
        return nil
    }

    func reset(_ action: ShortcutAction) {
        _ = change(action, to: action.defaultCombo)
    }

    /// While Settings records a shortcut, the current ones are let go.
    func suspend() {
        isSuspended = true
        apply()
    }

    func resume() {
        isSuspended = false
        apply()
    }
}
