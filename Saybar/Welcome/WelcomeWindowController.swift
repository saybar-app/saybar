import AppKit
import SwiftUI

/// Shows the welcome window on first launch, or from Settings › About.
final class WelcomeWindowController: NSObject, NSWindowDelegate {
    private let preferences: Preferences
    private let speechModel: SpeechModel
    private let shortcuts: ShortcutManager
    private var model = WelcomeModel()
    private var window: NSWindow?

    init(preferences: Preferences, speechModel: SpeechModel, shortcuts: ShortcutManager) {
        self.preferences = preferences
        self.speechModel = speechModel
        self.shortcuts = shortcuts
    }

    func show() {
        if window == nil {
            model = WelcomeModel()
            window = makeWindow()
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// A note saved during "Try it" finishes the welcome.
    func noteSaved(_ note: Note) {
        guard window?.isVisible == true, model.step == .tryIt, model.savedNote == nil else { return }
        model.savedNote = note
    }

    func windowWillClose(_ notification: Notification) {
        preferences.hasSeenWelcome = true
        window = nil
    }

    private func makeWindow() -> NSWindow {
        let view = WelcomeView(
            model: model,
            speechModel: speechModel,
            preferences: preferences,
            voiceShortcut: shortcuts.combo(for: .voiceNote),
            typedShortcut: shortcuts.combo(for: .typedNote),
            finish: { [weak self] in self?.window?.close() }
        )
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = Strings.Welcome.windowTitle
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }

    #if DEBUG
    var debugWindow: NSWindow? { window }
    var debugModel: WelcomeModel { model }
    #endif
}
