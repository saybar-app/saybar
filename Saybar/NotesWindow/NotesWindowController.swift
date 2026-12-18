import AppKit
import SwiftUI

/// Owns the Notes window. Opened from the menu, the shortcut, or a toast's related line.
final class NotesWindowController {
    private let model: NotesModel
    private var window: NSWindow?

    init(model: NotesModel) {
        self.model = model
    }

    func show(selecting noteID: UUID? = nil) {
        model.purgeExpired()
        model.reloadIfNeeded()
        if let noteID {
            model.reveal(noteID)
        }
        let window = self.window ?? makeWindow()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    #if DEBUG
    func debugShowGraph() {
        model.mode = .graph
        show()
    }

    var debugWindow: NSWindow? { window }

    /// Shows the window at its default size in a state set by `stage`, for screenshots.
    func debugStage(_ stage: (NotesModel) -> Void) -> NSWindow? {
        show()
        stage(model)
        window?.setContentSize(NSSize(width: Tokens.Metrics.windowDefaultWidth, height: Tokens.Metrics.windowDefaultHeight))
        return window
    }
    #endif

    private func makeWindow() -> NSWindow {
        let hosting = NSHostingController(rootView: NotesWindowView(model: model))
        hosting.sceneBridgingOptions = [.toolbars, .title]
        // The window keeps its own size; SwiftUI's ideal size would start it tiny.
        hosting.sizingOptions = []
        let contentRect = NSRect(x: 0, y: 0, width: Tokens.Metrics.windowDefaultWidth, height: Tokens.Metrics.windowDefaultHeight)
        hosting.view.frame = contentRect
        let window = NSWindow(
            contentRect: contentRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hosting
        window.toolbarStyle = .unified
        // No hairlines in the Notes window: the scene runs up under the toolbar.
        window.titlebarSeparatorStyle = .none
        // the toolbar holds only search and the List / Graph switch.
        window.titleVisibility = .hidden
        window.title = Strings.Notes.windowTitle
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: Tokens.Metrics.windowMinWidth, height: Tokens.Metrics.windowMinHeight)
        window.center()
        // A new frame name, so the larger default size applies once.
        window.setFrameAutosaveName("NotesWindow2")
        return window
    }
}
