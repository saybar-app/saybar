import AppKit

/// The menu-bar icon and its five-item menu.
final class StatusItemController: NSObject {
    struct Actions {
        var newVoiceNote: (() -> Void)?
        var newTypedNote: (() -> Void)?
        var openNotes: (() -> Void)?
        var openSettings: () -> Void
        /// Nil when updates aren't set up in this build.
        var checkForUpdates: (() -> Void)?
        var quit: () -> Void
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let actions: Actions
    private let shortcut: (ShortcutAction) -> KeyCombo
    private var isRecording = false
    private var blinkTask: Task<Void, Never>?

    init(actions: Actions, shortcut: @escaping (ShortcutAction) -> KeyCombo) {
        self.actions = actions
        self.shortcut = shortcut
        super.init()
        configureButton()
        statusItem.menu = makeMenu()
    }

    /// Rebuilds the menu, for when a shortcut changes.
    func refreshMenu() {
        statusItem.menu = makeMenu()
    }

    /// Settings › General › Show in menu bar.
    func setVisible(_ visible: Bool) {
        statusItem.isVisible = visible
    }

    /// The mascot blinks once as a note lands: the filled bubble, briefly.
    func blink() {
        guard !isRecording, let button = statusItem.button else { return }
        blinkTask?.cancel()
        button.image = Self.menuBarImage(Tokens.Artwork.menuBarIconFilled, description: Strings.Menu.statusItem)
        blinkTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Tokens.Motion.menuBarBlink))
            guard !Task.isCancelled, let self, !self.isRecording else { return }
            self.configureButton()
        }
    }

    /// Where the icon is on screen, for the capture pill to grow out of. Nil if it isn't showing.
    var iconFrame: NSRect? {
        guard let window = statusItem.button?.window, window.isVisible, window.frame.width > 0 else { return nil }
        return window.frame
    }

    /// Fills the icon with the accent colour while the microphone is live.
    func setRecording(_ isRecording: Bool) {
        self.isRecording = isRecording
        blinkTask?.cancel()
        guard let button = statusItem.button else { return }
        if isRecording {
            button.image = Self.menuBarImage(Tokens.Artwork.menuBarIconFilled, description: Strings.Menu.recording)
                .map { Self.tinted($0, Tokens.Palette.accentNS) }
            button.setAccessibilityLabel(Strings.Menu.recording)
        } else {
            configureButton()
        }
    }

    private func configureButton() {
        guard let button = statusItem.button else { return }
        button.image = Self.menuBarImage(Tokens.Artwork.menuBarIcon, description: Strings.Menu.statusItem)
        button.setAccessibilityLabel(Strings.Menu.statusItem)
    }

    /// A template image from the asset catalog, so macOS tints it for the menu bar.
    private static func menuBarImage(_ name: String, description: String) -> NSImage? {
        guard let image = NSImage(named: name)?.copy() as? NSImage else { return nil }
        image.isTemplate = true
        image.accessibilityDescription = description
        return image
    }

    /// The recording state keeps its marigold fill whatever the menu bar's appearance.
    private static func tinted(_ image: NSImage, _ color: NSColor) -> NSImage {
        let tinted = NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        tinted.isTemplate = false
        tinted.accessibilityDescription = image.accessibilityDescription
        return tinted
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(item(Strings.Menu.newVoiceNote, symbol: "mic", combo: shortcut(.voiceNote), action: #selector(newVoiceNote), enabled: actions.newVoiceNote != nil))
        menu.addItem(item(Strings.Menu.newTypedNote, symbol: "square.and.pencil", combo: shortcut(.typedNote), action: #selector(newTypedNote), enabled: actions.newTypedNote != nil))
        menu.addItem(item(Strings.Menu.openNotes, symbol: "rectangle.stack", combo: shortcut(.openNotes), action: #selector(openNotes), enabled: actions.openNotes != nil))
        menu.addItem(.separator())
        menu.addItem(item(Strings.Menu.settings, symbol: "gearshape", key: ",", action: #selector(openSettings)))
        if actions.checkForUpdates != nil {
            menu.addItem(item(Strings.Menu.checkForUpdates, symbol: "arrow.triangle.2.circlepath", action: #selector(checkForUpdates)))
        }
        menu.addItem(item(Strings.Menu.quit, symbol: "power", key: "q", action: #selector(quit)))
        return menu
    }

    private func item(_ title: String, symbol: String, combo: KeyCombo? = nil, key: String = "", action: Selector, enabled: Bool = true) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: combo?.menuKeyEquivalent ?? key)
        if let combo {
            item.keyEquivalentModifierMask = combo.menuModifierMask
        }
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        item.target = self
        item.isEnabled = enabled
        return item
    }

    @objc private func newVoiceNote() { actions.newVoiceNote?() }
    @objc private func newTypedNote() { actions.newTypedNote?() }
    @objc private func openNotes() { actions.openNotes?() }
    @objc private func openSettings() { actions.openSettings() }
    @objc private func checkForUpdates() { actions.checkForUpdates?() }
    @objc private func quit() { actions.quit() }
}
