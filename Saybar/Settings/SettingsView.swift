import SwiftUI

/// What Settings needs from the rest of the app.
struct SettingsContext {
    let shortcuts: ShortcutManager
    let speechModel: SpeechModel
    let store: NoteStore
    let updates: UpdateController
    let showWelcome: () -> Void
}

/// The settings window: the scene behind, a big title, pill tabs
/// across the top, and each group on a glass card.
struct SettingsView: View {
    @Bindable var preferences: Preferences
    let context: SettingsContext

    enum Tab: Hashable {
        case general
        case shortcuts
        case toast
        case ai
        case data
        case about
    }

    @State private var tab: Tab = Self.initialTab

    /// The tab a new Settings window opens on (debug screenshots set it).
    static var initialTab: Tab = .general

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Metrics.floatingPadding) {
            Text(Strings.Settings.title)
                .font(Tokens.Typography.display)
                .foregroundStyle(Tokens.Palette.ink)
                .accessibilityAddTraits(.isHeader)
            PillSwitch(selection: $tab, options: [
                .init(value: .general, title: Strings.Settings.generalTab),
                .init(value: .shortcuts, title: Strings.Settings.shortcutsTab),
                .init(value: .toast, title: Strings.Settings.toastSection),
                .init(value: .ai, title: Strings.Settings.aiTab),
                .init(value: .data, title: Strings.Settings.dataTab),
                .init(value: .about, title: Strings.Settings.aboutTab),
            ])
            GlassEffectContainer(spacing: Tokens.Metrics.floatingPadding) {
                VStack(alignment: .leading, spacing: Tokens.Metrics.floatingPadding) {
                    switch tab {
                    case .general: GeneralSettings(preferences: preferences)
                    case .shortcuts: ShortcutSettings(shortcuts: context.shortcuts)
                    case .toast: ToastSettings(preferences: preferences)
                    case .ai: AISettings(speechModel: context.speechModel)
                    case .data: DataSettings(store: context.store)
                    case .about: AboutSettings(updates: context.updates, showWelcome: context.showWelcome)
                    }
                }
                .id(tab)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, Tokens.Metrics.settingsPadding)
        .padding(.top, Tokens.Metrics.settingsTopPadding)
        .padding(.bottom, Tokens.Metrics.settingsPadding)
        .frame(width: Tokens.Metrics.settingsWidth, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            SceneBackdrop(categories: [], focus: nil)
        }
        .animation(Tokens.Motion.crossfade, value: tab)
    }
}

// MARK: General

private struct GeneralSettings: View {
    @Bindable var preferences: Preferences
    @State private var opensAtLogin = LoginItem.isEnabled
    @State private var loginError: String?

    var body: some View {
        SettingsCard(title: Strings.Settings.captureSection) {
            SettingsRow(label: Strings.Settings.voiceShortcut) {
                PillSwitch(selection: $preferences.captureMode, options: CaptureMode.allCases.map { .init(value: $0, title: $0.label) }, isGlass: false)
            }
        }
        SettingsCard(title: Strings.Settings.generalTab) {
            SettingsToggle(title: Strings.Settings.openAtLogin, isOn: Binding(get: { opensAtLogin }, set: { setOpensAtLogin($0) }))
            if LoginItem.needsApproval {
                SettingsHint(text: Strings.Settings.loginNeedsApproval)
                SettingsButton(title: Strings.Settings.openLoginItems) { LoginItem.openSystemSettings() }
            }
            if let loginError {
                SettingsHint(text: loginError)
            }
            SettingsToggle(title: Strings.Settings.showInMenuBar, isOn: $preferences.showsMenuBarIcon)
            if !preferences.showsMenuBarIcon {
                SettingsHint(text: Strings.Settings.hiddenIconHint)
            }
        }
    }

    private func setOpensAtLogin(_ on: Bool) {
        do {
            try LoginItem.set(on)
            loginError = nil
        } catch {
            loginError = Strings.Settings.loginFailed
        }
        opensAtLogin = LoginItem.isEnabled
    }
}

// MARK: Toast

private struct ToastSettings: View {
    @Bindable var preferences: Preferences

    var body: some View {
        SettingsCard(title: Strings.Settings.toastSection) {
            SettingsRow(label: Strings.Settings.position) {
                PillSwitch(selection: $preferences.toastPosition, options: ToastPosition.allCases.map { .init(value: $0, title: $0.label) }, isGlass: false)
            }
            SettingsRow(label: Strings.Settings.duration) {
                PillSwitch(selection: $preferences.toastDuration, options: Tokens.Timing.toastDurations.map { .init(value: $0, title: Strings.Settings.seconds(Int($0))) }, isGlass: false)
            }
            SettingsToggle(title: Strings.Settings.playSounds, isOn: $preferences.soundEnabled)
        }
    }
}

// MARK: AI

private struct AISettings: View {
    let speechModel: SpeechModel

    var body: some View {
        SettingsCard(title: Strings.Settings.voiceSection) {
            SettingsHint(text: speechText)
            switch speechModel.state {
            case .needsDownload:
                SettingsButton(title: Strings.Settings.downloadVoice, systemImage: "arrow.down.circle") { download() }
            case .failed:
                SettingsButton(title: Strings.Settings.tryAgain) { download() }
            default:
                EmptyView()
            }
        }
        SettingsCard(title: Strings.Settings.sortingSection) {
            SettingsHint(text: SortingStatus.current.message)
        }
        .task { await speechModel.refresh() }
    }

    private var speechText: String {
        switch speechModel.state {
        case .unknown: Strings.Settings.speechChecking
        case .ready: Strings.Settings.speechReady
        case .needsDownload: Strings.Settings.speechNeedsDownload
        case .downloading(let fraction): Strings.Settings.speechDownloading(Int((fraction * 100).rounded()))
        case .failed: Strings.Settings.speechFailed
        case .unsupported: Strings.Settings.speechUnsupported
        }
    }

    private func download() {
        Task { _ = await speechModel.ensureInstalled() }
    }
}

// MARK: About

private struct AboutSettings: View {
    @Bindable var updates: UpdateController
    let showWelcome: () -> Void

    private var info: [String: Any] { Bundle.main.infoDictionary ?? [:] }

    private var sourceURL: URL? {
        (info["SaybarSourceURL"] as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }
    }

    var body: some View {
        SettingsCard(title: nil) {
            HStack(spacing: Tokens.Metrics.unit * 3) {
                Mascot(pose: .idle, size: Tokens.Metrics.aboutMascotSize)
                VStack(alignment: .leading, spacing: Tokens.Metrics.unit) {
                    Text(Strings.appName)
                        .font(Tokens.Typography.name)
                        .foregroundStyle(Tokens.Palette.ink)
                    Text(Strings.Settings.version(info["CFBundleShortVersionString"] as? String ?? "", info["CFBundleVersion"] as? String ?? ""))
                        .font(Tokens.Typography.control)
                        .foregroundStyle(Tokens.Palette.inkQuiet)
                }
            }
            .accessibilityElement(children: .combine)
            SettingsHint(text: Strings.Settings.openSource)
            HStack(spacing: Tokens.Metrics.unit * 2) {
                if let sourceURL {
                    SettingsButton(title: Strings.Settings.sourceCode, systemImage: "chevron.left.forwardslash.chevron.right") {
                        NSWorkspace.shared.open(sourceURL)
                    }
                }
                SettingsButton(title: Strings.Settings.showWelcome, systemImage: "hand.wave") { showWelcome() }
            }
        }
        if updates.isAvailable {
            SettingsCard(title: Strings.Settings.checkForUpdates) {
                SettingsToggle(title: Strings.Settings.checkAutomatically, isOn: $updates.checksAutomatically)
                SettingsHint(text: Strings.Settings.updatesHint)
                SettingsButton(title: Strings.Settings.checkForUpdates, systemImage: "arrow.triangle.2.circlepath") { updates.checkForUpdates() }
            }
        }
    }
}
