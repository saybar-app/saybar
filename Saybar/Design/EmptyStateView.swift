import SwiftUI

/// The mascot large, one friendly sentence, and optionally a shortcut as key caps.
/// Asleep when there's nothing here; idle when a search finds nothing.
struct EmptyStateView: View {
    let message: String
    var shortcut: KeyCombo?
    var pose: Mascot.Pose = .asleep

    var body: some View {
        VStack(spacing: Tokens.Metrics.unit * 4) {
            Mascot(pose: pose, size: Tokens.Metrics.emptyMascotSize)
            Text(message)
                .font(Tokens.Typography.note)
                .foregroundStyle(Tokens.Palette.ink)
                .multilineTextAlignment(.center)
            if let shortcut {
                KeyCaps(combo: shortcut)
            }
        }
        .padding(Tokens.Metrics.floatingPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// A shortcut drawn as key caps: ⌃ ⌥ Space.
struct KeyCaps: View {
    let combo: KeyCombo

    private var keys: [String] {
        combo.modifierGlyphs + [combo.keyGlyph ?? Strings.Notes.spaceKey]
    }

    var body: some View {
        HStack(spacing: Tokens.Metrics.unit * 1.5) {
            ForEach(keys, id: \.self) { key in
                Text(key)
                    .font(Tokens.Typography.control)
                    .foregroundStyle(Tokens.Palette.ink)
                    .padding(.horizontal, Tokens.Metrics.keyCapPadding)
                    .frame(minWidth: Tokens.Metrics.keyCapHeight, minHeight: Tokens.Metrics.keyCapHeight)
                    .background(
                        RoundedRectangle(cornerRadius: Tokens.Metrics.keyCapRadius, style: .continuous)
                            .fill(Tokens.Palette.cardFill.opacity(Tokens.Palette.cardHoverOpacity))
                    )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Strings.Notes.shortcutLabel(keys))
    }
}
