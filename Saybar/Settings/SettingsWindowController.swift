import AppKit
import SwiftUI

/// Owns the Settings window. A plain AppKit window so it opens reliably from the status-item menu.
final class SettingsWindowController {
    private let preferences: Preferences
    private var context: SettingsContext?
    private var window: NSWindow?

    init(preferences: Preferences) {
        self.preferences = preferences
    }

    #if DEBUG
    var debugWindow: NSWindow? { window }

    /// Closes and forgets the window, so the next `show()` builds it afresh.
    func debugDiscardWindow() {
        window?.close()
        window = nil
    }
    #endif

    /// Hands Settings what it needs from the rest of the app; call once at launch.
    func configure(_ context: SettingsContext) {
        self.context = context
    }

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        guard let context else { preconditionFailure("Settings shown before it was configured") }
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(preferences: preferences, context: context)))
        window.title = Strings.Settings.title
        // The scene runs under a clear title bar; the big title is in the content.
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}
