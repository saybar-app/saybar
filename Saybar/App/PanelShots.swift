#if DEBUG
import AppKit

/// Debug only: screenshots of the floating panels and Settings, light and dark: a toast for a
/// stand-in note that is never saved, the capture pill growing out of the menu-bar icon and
/// collapsing back (as filmstrips), and the Settings window.
enum PanelShots {
    static func run(toastCenter: ToastCenter, voiceCapture: VoiceCaptureController, settings: SettingsWindowController, welcome: WelcomeWindowController?, into directory: URL) async {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        func shot(_ window: NSWindow?, _ name: String) async {
            guard let window else { return }
            try? await WindowShots.capture(window, to: directory.appending(path: "\(name).png"))
        }
        for (scheme, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)

            let note = Note(id: UUID(), text: Strings.Debug.sampleToast, createdAt: .now, updatedAt: .now, source: .voice, embedding: nil, keywords: nil, deletedAt: nil)
            toastCenter.show(note: note, chip: toastCenter.categories().first.map { .filed($0) } ?? .inbox)
            try? await Task.sleep(for: .seconds(1))
            let pillPanel = voiceCapture.debugShowPill(nil)
            let toastPanel = NSApp.windows.first { $0 is FloatingPanel && $0.isVisible && $0 !== pillPanel }
            await shot(toastPanel, "toast-\(scheme)")
            if let id = toastCenter.toasts.last?.id { toastCenter.dismiss(id) }
            try? await Task.sleep(for: .seconds(0.6))

            let pill = voiceCapture.debugShowPill(Strings.Debug.samplePill)
            for frame in 0..<5 { await shot(pill, "pill-open-\(scheme)-\(frame)") }
            try? await Task.sleep(for: .seconds(0.8))
            await shot(pill, "pill-\(scheme)")
            _ = voiceCapture.debugShowPill(nil)
            for frame in 0..<3 { await shot(pill, "pill-close-\(scheme)-\(frame)") }
            try? await Task.sleep(for: .seconds(0.5))

            let tabs: [(String, SettingsView.Tab)] = [("general", .general), ("shortcuts", .shortcuts), ("toast", .toast), ("ai", .ai), ("data", .data), ("about", .about)]
            for (name, tab) in tabs {
                settings.debugDiscardWindow()
                SettingsView.initialTab = tab
                settings.show()
                try? await Task.sleep(for: .seconds(1.2))
                await shot(settings.debugWindow, "settings-\(name)-\(scheme)")
            }
            settings.debugDiscardWindow()
            SettingsView.initialTab = .general

            if let welcome {
                welcome.show()
                for step in WelcomeModel.Step.allCases {
                    welcome.debugModel.step = step
                    try? await Task.sleep(for: .seconds(step == .intro ? 2.4 : 1.2))
                    await shot(welcome.debugWindow, "welcome-\(step)-\(scheme)")
                }
                welcome.debugWindow?.orderOut(nil)
            }
        }
        NSApp.appearance = nil
        settings.debugWindow?.close()
        FileManager.default.createFile(atPath: directory.appending(path: "done").path(), contents: nil)
    }
}
#endif
