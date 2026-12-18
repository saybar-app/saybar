import AppKit
import SwiftUI

/// Settings › Shortcuts: the three global shortcuts, each with a recorder and a reset.
struct ShortcutSettings: View {
    let shortcuts: ShortcutManager

    @State private var recording: ShortcutAction?
    @State private var problems: [ShortcutAction: String] = [:]

    var body: some View {
        SettingsCard(title: Strings.Settings.shortcutsTab) {
            ForEach(ShortcutAction.allCases, id: \.self) { action in
                SettingsRow(label: title(for: action)) {
                    HStack(spacing: Tokens.Metrics.unit * 2) {
                        ShortcutRecorder(
                            combo: shortcuts.combo(for: action),
                            isRecording: recording == action,
                            begin: { begin(action) },
                            finish: { finish(action, with: $0) }
                        )
                        if shortcuts.combo(for: action) != action.defaultCombo {
                            SettingsButton(title: Strings.Settings.resetShortcut) {
                                shortcuts.reset(action)
                                problems[action] = nil
                            }
                        }
                    }
                }
                if let problem = problems[action] ?? (shortcuts.unavailable.contains(action) ? Strings.Settings.shortcutUnavailable : nil) {
                    SettingsHint(text: problem)
                }
            }
            SettingsHint(text: Strings.Settings.shortcutsHint)
        }
        .onDisappear {
            if recording != nil { shortcuts.resume() }
        }
    }

    private func title(for action: ShortcutAction) -> String {
        switch action {
        case .voiceNote: Strings.Settings.voiceNoteShortcut
        case .typedNote: Strings.Settings.typedNoteShortcut
        case .openNotes: Strings.Settings.openNotesShortcut
        }
    }

    private func begin(_ action: ShortcutAction) {
        if recording == nil { shortcuts.suspend() }
        recording = action
        problems[action] = nil
    }

    /// `nil` means the recording was cancelled.
    private func finish(_ action: ShortcutAction, with combo: KeyCombo?) {
        recording = nil
        shortcuts.resume()
        guard let combo else { return }
        switch shortcuts.change(action, to: combo) {
        case .needsModifier?: problems[action] = Strings.Settings.needsModifier
        case .reserved?: problems[action] = Strings.Settings.reservedShortcut
        case .sameAs(let other)?: problems[action] = Strings.Settings.sameShortcut(title(for: other))
        case nil: problems[action] = nil
        }
    }
}

/// Shows a shortcut as key caps; clicked, it waits for the next key press.
struct ShortcutRecorder: View {
    let combo: KeyCombo
    let isRecording: Bool
    let begin: () -> Void
    let finish: (KeyCombo?) -> Void

    @State private var monitor: Any?

    var body: some View {
        Button(action: begin) {
            Group {
                if isRecording {
                    Text(Strings.Settings.recordShortcut)
                        .font(Tokens.Typography.control)
                        .foregroundStyle(Tokens.Palette.accentInk)
                        .padding(.horizontal, Tokens.Metrics.pillSwitchPadding)
                        .frame(height: Tokens.Metrics.controlHeight)
                        .background(Capsule().fill(Tokens.Palette.accent))
                } else {
                    KeyCaps(combo: combo)
                        .padding(.horizontal, Tokens.Metrics.unit)
                        .frame(height: Tokens.Metrics.controlHeight)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .onChange(of: isRecording, initial: true) { _, recording in
            recording ? listen() : stopListening()
        }
        .onDisappear(perform: stopListening)
    }

    private func listen() {
        stopListening()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let pressed = KeyCombo(keyCode: event.keyCode, modifiers: event.modifierFlags)
            let isPlainEscape = event.keyCode == 53 && event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty
            finish(isPlainEscape ? nil : pressed)
            return nil
        }
    }

    private func stopListening() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
