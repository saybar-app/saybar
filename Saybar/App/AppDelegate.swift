import AppKit
import os

/// Composition root: builds the store and the app's controllers, and wires them together.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "App")

    private var store: NoteStore?
    private var preferences: Preferences?
    private var hotKeys: HotKeyCenter?
    private var statusItem: StatusItemController?
    private var settingsWindow: SettingsWindowController?
    private var toastCenter: ToastCenter?
    private var toastPanel: ToastPanelController?
    private var capture: CaptureCoordinator?
    private var typedCapture: TypedCaptureController?
    private var speechModel: SpeechModel?
    private var voiceCapture: VoiceCaptureController?
    private var sounds: SoundPlayer?
    private var processor: NoteProcessor?
    private var notesWindow: NotesWindowController?
    private var shortcuts: ShortcutManager?
    private var welcome: WelcomeWindowController?
    private var updates: UpdateController?
    /// Whether macOS opened the app at login, rather than the user opening it.
    private var launchedAsLoginItem = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return }
        launchedAsLoginItem = event.eventID == AEEventID(kAEOpenApplication)
            && event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    /// Opening the app again from Finder or Spotlight while it runs.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if preferences?.showsMenuBarIcon == false {
            settingsWindow?.show()
        }
        return true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !AppRuntime.isRunningTests else { return }
        NSApp.mainMenu = MainMenu.make()

        let store: NoteStore
        do {
            store = try NoteStore.openDefault()
        } catch {
            Self.log.fault("Store failed to open: \(String(describing: error))")
            presentStoreFailure()
            NSApp.terminate(nil)
            return
        }

        let preferences = Preferences()
        let settingsWindow = SettingsWindowController(preferences: preferences)

        let sounds = SoundPlayer(preferences: preferences)
        let toastCenter = ToastCenter(store: store, preferences: preferences, sounds: sounds)
        let toastPanel = ToastPanelController(center: toastCenter, preferences: preferences)
        toastCenter.presenter = toastPanel

        let processor = NoteProcessor(store: store)
        Task {
            await processor.backfillFeatures()
            await processor.reviewAIFilingOnce()
        }
        let capture = CaptureCoordinator(store: store, toasts: toastCenter, sounds: sounds, processor: processor)
        let typedCapture = TypedCaptureController(
            onSubmit: { capture.saveTyped($0) },
            onCancel: { sounds.play(.captureCancelled) }
        )
        typedCapture.onShow = { capture.captureStarted() }

        let hotKeys = HotKeyCenter()
        let shortcuts = ShortcutManager(center: hotKeys, preferences: preferences)
        shortcuts.setHandler(for: .typedNote, onPress: { typedCapture.show() })

        let speechModel = SpeechModel()
        Task { await speechModel.refresh() }
        let voiceCapture = VoiceCaptureController(
            speechModel: speechModel,
            preferences: preferences,
            hotKeys: hotKeys,
            sounds: sounds,
            save: { capture.saveVoice($0) },
            message: { toastCenter.showMessage($0, action: $1) }
        )
        shortcuts.setHandler(for: .voiceNote, onPress: { voiceCapture.shortcutPressed() }, onRelease: { voiceCapture.shortcutReleased() })

        let notesModel = NotesModel(store: store, processor: processor)
        notesModel.playSound = { sounds.play($0) }
        let notesWindow = NotesWindowController(model: notesModel)
        toastCenter.onOpenNote = { notesWindow.show(selecting: $0) }
        shortcuts.setHandler(for: .openNotes, onPress: { notesWindow.show() })
        shortcuts.apply()

        let updates = UpdateController()
        let welcome = WelcomeWindowController(preferences: preferences, speechModel: speechModel, shortcuts: shortcuts)
        capture.onNoteSaved { welcome.noteSaved($0) }
        settingsWindow.configure(.init(
            shortcuts: shortcuts,
            speechModel: speechModel,
            store: store,
            updates: updates,
            showWelcome: { welcome.show() }
        ))

        let statusItem = StatusItemController(actions: .init(
            newVoiceNote: { voiceCapture.startFromMenu() },
            newTypedNote: { typedCapture.show() },
            openNotes: { notesWindow.show() },
            openSettings: { settingsWindow.show() },
            checkForUpdates: updates.isAvailable ? { updates.checkForUpdates() } : nil,
            quit: { NSApp.terminate(nil) }
        ), shortcut: { shortcuts.combo(for: $0) })
        shortcuts.onChange = { statusItem.refreshMenu() }
        statusItem.setVisible(preferences.showsMenuBarIcon)
        preferences.onMenuBarIconChange = { statusItem.setVisible($0) }
        capture.onNoteSaved { _ in statusItem.blink() }
        voiceCapture.menuBarIconFrame = { statusItem.iconFrame }
        voiceCapture.onRecordingChange = { isRecording in
            statusItem.setRecording(isRecording)
            if isRecording { capture.captureStarted() }
        }
        self.statusItem = statusItem

        self.store = store
        self.preferences = preferences
        self.settingsWindow = settingsWindow
        self.toastCenter = toastCenter
        self.toastPanel = toastPanel
        self.capture = capture
        self.typedCapture = typedCapture
        self.speechModel = speechModel
        self.voiceCapture = voiceCapture
        self.sounds = sounds
        self.processor = processor
        self.notesWindow = notesWindow
        self.hotKeys = hotKeys
        self.shortcuts = shortcuts
        self.welcome = welcome
        self.updates = updates

        // With the menu-bar icon hidden, opening the app by hand shows Settings so there's
        // always a way back. A first launch shows the welcome instead.
        if !preferences.hasSeenWelcome {
            welcome.show()
        } else if !preferences.showsMenuBarIcon, !launchedAsLoginItem {
            settingsWindow.show()
        }

        #if DEBUG
        DebugHooks.run(capture: capture, typedCapture: typedCapture, toastCenter: toastCenter, speechModel: speechModel, voiceCapture: voiceCapture, notesWindow: notesWindow, settingsWindow: settingsWindow, welcome: welcome)
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        voiceCapture?.cancel()
        hotKeys?.unregisterAll()
    }

    private func presentStoreFailure() {
        let alert = NSAlert()
        alert.messageText = Strings.Errors.storeOpenFailedTitle
        alert.informativeText = Strings.Errors.storeOpenFailedBody
        alert.addButton(withTitle: Strings.Errors.ok)
        NSApp.activate()
        alert.runModal()
    }
}
