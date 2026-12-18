import SwiftUI

/// The open note as a floating glass card over the right of the content. Its
/// content crossfades when another note opens; Escape closes it.
struct NoteDetailCard: View {
    let model: NotesModel
    let note: Note

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Metrics.floatingRadius, style: .continuous)
        ZStack {
            NoteDetailView(model: model, note: note)
                .id(note.id)
                .transition(.opacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .glassSurface(shape)
        .shadow(color: Tokens.Palette.floatingShadow, radius: Tokens.Metrics.shadowRadius, y: Tokens.Metrics.shadowY)
        .animation(Tokens.Motion.crossfade, value: note.id)
        .onExitCommand { model.selectedNoteID = nil }
    }
}

/// Grows the detail card out of the note card it shows: scaled down toward that card's centre
/// and transparent when off.
struct RiseFromCard: ViewModifier {
    let isOff: Bool
    let anchor: UnitPoint

    func body(content: Content) -> some View {
        content
            .scaleEffect(isOff ? Tokens.Motion.detailRiseScale : 1, anchor: anchor)
            .opacity(isOff ? 0 : 1)
    }
}

extension AnyTransition {
    /// The detail card rising out of `source` (in the content's coordinates) into `card`.
    static func rise(from source: CGRect?, into card: CGRect) -> AnyTransition {
        guard let source, card.width > 0, card.height > 0 else { return .opacity.combined(with: .scale(scale: 0.96)) }
        let anchor = UnitPoint(x: (source.midX - card.minX) / card.width, y: (source.midY - card.minY) / card.height)
        return .modifier(active: RiseFromCard(isOff: true, anchor: anchor), identity: RiseFromCard(isOff: false, anchor: anchor))
    }
}
