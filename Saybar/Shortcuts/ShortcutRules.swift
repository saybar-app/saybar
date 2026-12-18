import Carbon.HIToolbox

/// The app's three global shortcuts.
nonisolated enum ShortcutAction: String, CaseIterable, Codable, Sendable {
    case voiceNote
    case typedNote
    case openNotes

    var defaultCombo: KeyCombo {
        switch self {
        case .voiceNote: .voiceNote
        case .typedNote: .typedNote
        case .openNotes: .openNotes
        }
    }
}

/// What makes a shortcut unusable.
nonisolated enum ShortcutProblem: Equatable, Sendable {
    /// A global shortcut needs Control, Option or Command, or it would swallow ordinary typing.
    case needsModifier
    /// Escape cancels a recording; the others belong to the system.
    case reserved
    /// Another of the app's shortcuts already uses it.
    case sameAs(ShortcutAction)
}

nonisolated enum ShortcutRules {
    private static let systemCombos: [KeyCombo] = [
        KeyCombo(keyCode: UInt32(kVK_ANSI_Q), carbonModifiers: UInt32(cmdKey)),
        KeyCombo(keyCode: UInt32(kVK_ANSI_W), carbonModifiers: UInt32(cmdKey)),
        KeyCombo(keyCode: UInt32(kVK_Tab), carbonModifiers: UInt32(cmdKey)),
        KeyCombo(keyCode: UInt32(kVK_Space), carbonModifiers: UInt32(cmdKey)),
    ]

    static func problem(with combo: KeyCombo, for action: ShortcutAction, among current: [ShortcutAction: KeyCombo]) -> ShortcutProblem? {
        let required = UInt32(controlKey | optionKey | cmdKey)
        guard combo.carbonModifiers & required != 0 else { return .needsModifier }
        if combo.keyCode == UInt32(kVK_Escape) || systemCombos.contains(combo) { return .reserved }
        if let other = ShortcutAction.allCases.first(where: { $0 != action && current[$0] == combo }) {
            return .sameAs(other)
        }
        return nil
    }
}
