import AppKit

/// A hidden main menu. The app has no menu bar of its own, but text fields need the Edit
/// key equivalents (copy, paste, undo) and windows need Close.
enum MainMenu {
    static func make() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: Strings.MainMenu.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        main.addItem(submenu(appMenu, title: Strings.appName))

        let edit = NSMenu(title: Strings.MainMenu.edit)
        edit.addItem(NSMenuItem(title: Strings.MainMenu.undo, action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: Strings.MainMenu.redo, action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(redo)
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: Strings.MainMenu.cut, action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: Strings.MainMenu.copy, action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: Strings.MainMenu.paste, action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: Strings.MainMenu.selectAll, action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        main.addItem(submenu(edit, title: Strings.MainMenu.edit))

        let window = NSMenu(title: Strings.MainMenu.window)
        window.addItem(NSMenuItem(title: Strings.MainMenu.close, action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        main.addItem(submenu(window, title: Strings.MainMenu.window))

        return main
    }

    private static func submenu(_ menu: NSMenu, title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }
}
