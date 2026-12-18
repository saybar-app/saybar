import SwiftUI

/// A note in the list: a soft card on the scene with the note first, then a
/// quiet line with the voice glyph, the time and its categories. A thin glow in the primary
/// category's colour runs down the leading edge.
struct NoteCard: View {
    let note: Note
    let categories: [Category]
    let isSelected: Bool
    let action: () -> Void

    @State private var flash = 0.0

    private var tint: Color? {
        categories.first.map { Tokens.Palette.category($0.colorIndex) }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Tokens.Metrics.unit * 2) {
                Text(note.text)
                    .font(Tokens.Typography.note)
                    .foregroundStyle(Tokens.Palette.ink)
                    .lineLimit(Tokens.Metrics.rowLineLimit)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                NoteMetaLine(note: note, categories: categories)
            }
            .padding(Tokens.Metrics.cardPadding)
            .overlay {
                if let tint {
                    RoundedRectangle(cornerRadius: Tokens.Metrics.cardRadius, style: .continuous)
                        .fill(tint.opacity(flash))
                        .allowsHitTesting(false)
                }
            }
        }
        .buttonStyle(NoteCardStyle(tint: tint, isSelected: isSelected))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Strings.Notes.cardLabel(note.text, time: note.createdAt, categories: categories.map(\.displayName), isVoice: note.source == .voice))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onAppear { flashIfNew() }
        .onChange(of: categories.first?.id) { flashIfNew() }
    }

    /// A note that has just landed, or just been filed, flashes its category colour once.
    private func flashIfNew() {
        guard tint != nil, Date.now.timeIntervalSince(note.createdAt) < Tokens.Timing.cardFlashWindow else { return }
        flash = Tokens.Palette.cardFlashOpacity
        withAnimation(Tokens.Motion.cardFlash) { flash = 0 }
    }
}

/// The quiet line under a note: voice glyph, time and category tags.
struct NoteMetaLine: View {
    let note: Note
    let categories: [Category]

    var body: some View {
        HStack(spacing: Tokens.Metrics.unit * 1.5) {
            if note.source == .voice {
                Image(systemName: "waveform")
                    .font(Tokens.Typography.caption)
                    .foregroundStyle(Tokens.Palette.inkQuiet)
            }
            Text(note.createdAt, format: .dateTime.hour().minute())
                .font(Tokens.Typography.caption)
                .foregroundStyle(Tokens.Palette.inkQuiet)
            ForEach(categories) { category in
                CategoryTag(category)
            }
        }
    }
}

/// The card's look and feel: hover brightens the veil and lifts it a point, press scales it to
/// 0.98, and a selected card gets a marigold ring and a fill tinted with its category colour.
struct NoteCardStyle: ButtonStyle {
    let tint: Color?
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        NoteCardBody(configuration: configuration, tint: tint, isSelected: isSelected)
    }
}

private struct NoteCardBody: View {
    let configuration: ButtonStyleConfiguration
    let tint: Color?
    let isSelected: Bool

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .cardSurface(tint: tint, isSelected: isSelected, isHovered: isHovered)
            .offset(y: isHovered && !reduceMotion ? -Tokens.Motion.hoverLift : 0)
            .scaleEffect(configuration.isPressed && !reduceMotion ? Tokens.Motion.cardPressScale : 1)
            .animation(reduceMotion ? Tokens.Motion.fade : Tokens.Motion.press, value: configuration.isPressed)
            .animation(Tokens.Motion.hover, value: isHovered)
            .onHover { isHovered = $0 }
    }
}

extension View {
    /// The card veil, the category's edge glow, and the selection ring.
    func cardSurface(tint: Color?, isSelected: Bool, isHovered: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Metrics.cardRadius, style: .continuous)
        return background {
            ZStack(alignment: .leading) {
                shape.fill(Tokens.Palette.cardFill.opacity(isHovered ? Tokens.Palette.cardHoverOpacity : Tokens.Palette.cardFillOpacity))
                if isSelected {
                    shape.fill(tint?.opacity(Tokens.Palette.cardSelectedTint) ?? Tokens.Palette.selectionNeutral)
                }
                if let tint {
                    LinearGradient(colors: [tint.opacity(Tokens.Palette.cardEdgeGlowOpacity), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: Tokens.Metrics.cardEdgeGlowWidth)
                    Capsule()
                        .fill(tint)
                        .frame(width: Tokens.Metrics.cardEdgeWidth)
                        .padding(.vertical, Tokens.Metrics.cardEdgeInset)
                }
            }
            .clipShape(shape)
        }
        .overlay {
            if isSelected {
                shape.strokeBorder(Tokens.Palette.accent, lineWidth: Tokens.Metrics.cardRingWidth)
            }
        }
        .contentShape(shape)
    }
}

/// Where each visible card sits in the content, kept outside SwiftUI's state so scrolling
/// doesn't redraw the window. The detail card grows out of the selected one.
final class NoteCardFrames {
    var frames: [UUID: CGRect] = [:]
    nonisolated static let space = "notesContent"
}
