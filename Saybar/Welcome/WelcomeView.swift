import AppKit
import SwiftUI

/// The welcome window: three short steps on the scene, in glass cards.
struct WelcomeView: View {
    @Bindable var model: WelcomeModel
    let speechModel: SpeechModel
    let preferences: Preferences
    let voiceShortcut: KeyCombo
    let typedShortcut: KeyCombo
    let finish: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Metrics.floatingPadding) {
            HStack(alignment: .center, spacing: Tokens.Metrics.floatingPadding) {
                Text(title)
                    .font(Tokens.Typography.display)
                    .foregroundStyle(Tokens.Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Mascot(pose: mascotPose, size: Tokens.Metrics.welcomeMascotSize)
                    .id(model.step)
                    .transition(.opacity)
            }
            Group {
                switch model.step {
                case .intro: intro
                case .microphone: microphone
                case .tryIt: tryIt
                }
            }
            .id(model.step)
            .transition(.opacity)
            footer
        }
        .padding(.horizontal, Tokens.Metrics.settingsPadding)
        .padding(.top, Tokens.Metrics.settingsTopPadding)
        .padding(.bottom, Tokens.Metrics.settingsPadding)
        .frame(width: Tokens.Metrics.welcomeWidth, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background { SceneBackdrop(categories: [], focus: nil) }
        .animation(Tokens.Motion.crossfade, value: model.step)
        .animation(Tokens.Motion.crossfade, value: model.savedNote?.id)
    }

    /// Idle to say hello, listening for the microphone, done when it's time to try it.
    private var mascotPose: Mascot.Pose {
        switch model.step {
        case .intro: .idle
        case .microphone: .listening
        case .tryIt: .done
        }
    }

    private var title: String {
        switch model.step {
        case .intro: Strings.Welcome.introTitle
        case .microphone: Strings.Welcome.micTitle
        case .tryIt: Strings.Welcome.tryTitle
        }
    }

    // MARK: Steps

    private var intro: some View {
        SettingsCard(title: nil) {
            Text(Strings.Welcome.introBody)
                .font(Tokens.Typography.note)
                .foregroundStyle(Tokens.Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            WelcomeDemo()
                .frame(maxWidth: .infinity)
                .frame(height: Tokens.Metrics.welcomeDemoHeight)
        }
    }

    private var microphone: some View {
        SettingsCard(title: nil) {
            Text(Strings.Welcome.micBody)
                .font(Tokens.Typography.note)
                .foregroundStyle(Tokens.Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            switch model.microphone {
            case .granted:
                Label(Strings.Welcome.micGranted, systemImage: "checkmark.circle.fill")
                    .font(Tokens.Typography.control)
                    .foregroundStyle(Tokens.Palette.ink)
            case .undetermined:
                PrimaryButton(title: Strings.Welcome.allowMicrophone, systemImage: "mic") {
                    Task { await model.askForMicrophone() }
                }
            case .denied:
                SettingsHint(text: Strings.Welcome.micDenied)
                SettingsButton(title: Strings.Welcome.openSystemSettings, systemImage: "gear") {
                    if let url = MicrophoneAccess.settingsURL { NSWorkspace.shared.open(url) }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.microphone = MicrophoneAccess.status
        }
    }

    private var tryIt: some View {
        SettingsCard(title: nil) {
            if let saved = model.savedNote {
                Label(Strings.Welcome.trySaved, systemImage: "checkmark.circle.fill")
                    .font(Tokens.Typography.note)
                    .foregroundStyle(Tokens.Palette.ink)
                Text(saved.text)
                    .font(Tokens.Typography.control)
                    .foregroundStyle(Tokens.Palette.inkQuiet)
                    .lineLimit(2)
            } else {
                switch speechModel.state {
                case .ready, .unknown:
                    Text(preferences.captureMode == .holdToTalk ? Strings.Welcome.tryHold : Strings.Welcome.tryTap)
                        .font(Tokens.Typography.note)
                        .foregroundStyle(Tokens.Palette.ink)
                    KeyCaps(combo: voiceShortcut)
                case .downloading(let fraction):
                    Text(Strings.Welcome.preparingProgress(Int((fraction * 100).rounded())))
                        .font(Tokens.Typography.note)
                        .foregroundStyle(Tokens.Palette.ink)
                    ProgressView(value: fraction)
                        .tint(Tokens.Palette.accent)
                case .needsDownload:
                    Text(Strings.Welcome.tryPreparing)
                        .font(Tokens.Typography.note)
                        .foregroundStyle(Tokens.Palette.ink)
                case .failed:
                    SettingsHint(text: Strings.Settings.speechFailed)
                    SettingsButton(title: Strings.Settings.tryAgain) { prepareVoice() }
                case .unsupported:
                    SettingsHint(text: Strings.Settings.speechUnsupported)
                }
                SettingsHint(text: Strings.Welcome.tryTyping)
                KeyCaps(combo: typedShortcut)
            }
        }
        .task { prepareVoice() }
    }

    private func prepareVoice() {
        Task { _ = await speechModel.ensureInstalled() }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: Tokens.Metrics.unit * 2) {
            ForEach(WelcomeModel.Step.allCases, id: \.self) { step in
                Circle()
                    .fill(step == model.step ? Tokens.Palette.accent : Tokens.Palette.badgeFill)
                    .frame(width: Tokens.Metrics.welcomeStepDot, height: Tokens.Metrics.welcomeStepDot)
            }
            .accessibilityHidden(true)
            Spacer(minLength: 0)
            if model.step != .intro {
                SettingsButton(title: Strings.Welcome.back) { model.back() }
            }
            PrimaryButton(title: model.isLastStep ? Strings.Welcome.done : Strings.Welcome.next) {
                model.isLastStep ? finish() : model.next()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Strings.Welcome.step(model.step.rawValue + 1, of: WelcomeModel.Step.allCases.count))
    }
}

/// The primary action: a marigold capsule with accent ink.
struct PrimaryButton: View {
    let title: String
    var systemImage: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let systemImage {
                    Label(title, systemImage: systemImage)
                } else {
                    Text(title)
                }
            }
            .font(Tokens.Typography.control)
            .foregroundStyle(Tokens.Palette.accentInk)
            .padding(.horizontal, Tokens.Metrics.pillSwitchPadding)
            .frame(height: Tokens.Metrics.controlHeight)
            .background(Capsule().fill(Tokens.Palette.accent))
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .keyboardShortcut(.defaultAction)
    }
}
