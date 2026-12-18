import SwiftUI

/// A group of settings on a glass card.
struct SettingsCard<Content: View>: View {
    /// Nil when the window's big title already says it.
    let title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Metrics.unit * 3) {
            if let title {
                Text(title)
                    .font(Tokens.Typography.name)
                    .foregroundStyle(Tokens.Palette.inkQuiet)
                    .accessibilityAddTraits(.isHeader)
            }
            content
        }
        .padding(Tokens.Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(RoundedRectangle(cornerRadius: Tokens.Metrics.cardRadius, style: .continuous))
    }
}

/// A label with its control underneath.
struct SettingsRow<Control: View>: View {
    let label: String
    @ViewBuilder let control: Control

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Metrics.unit * 2) {
            Text(label)
                .font(Tokens.Typography.control)
                .foregroundStyle(Tokens.Palette.ink)
            control
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// A marigold switch with its label.
struct SettingsToggle: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title)
                .font(Tokens.Typography.control)
                .foregroundStyle(Tokens.Palette.ink)
        }
        .toggleStyle(.switch)
        .controlSize(.large)
        .tint(Tokens.Palette.accent)
        .frame(minHeight: Tokens.Metrics.controlHeight)
    }
}

/// A 34-point capsule button with hover and press; `isDestructive` tints it red.
struct SettingsButton: View {
    let title: String
    var systemImage: String?
    var isDestructive = false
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
            .foregroundStyle(isDestructive ? Tokens.Palette.danger : Tokens.Palette.ink)
            .padding(.horizontal, Tokens.Metrics.pillSwitchPadding)
            .frame(height: Tokens.Metrics.controlHeight)
            .background(Capsule().fill(isDestructive ? Tokens.Palette.danger.opacity(Tokens.Palette.dangerFillOpacity) : Tokens.Palette.badgeFill))
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
    }
}

/// Quiet explanatory text under a setting.
struct SettingsHint: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Tokens.Typography.caption)
            .foregroundStyle(Tokens.Palette.inkQuiet)
            .fixedSize(horizontal: false, vertical: true)
    }
}
