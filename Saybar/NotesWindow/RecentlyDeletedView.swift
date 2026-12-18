import SwiftUI

/// Deleted notes, kept for 30 days, as cards like the rest of the window. Restore puts
/// a note back where it was.
struct RecentlyDeletedView: View {
    let model: NotesModel
    let columnWidth: CGFloat

    @State private var deletingNow: Note?
    @State private var isEmptying = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Tokens.Metrics.cardSpacing) {
                ForEach(model.deletedNotes) { note in
                    DeletedNoteCard(note: note, daysLeft: model.daysUntilRemoval(of: note)) {
                        model.restore(note.id)
                    }
                    .contextMenu {
                        Button(Strings.Notes.restore) { model.restore(note.id) }
                        Button(Strings.Notes.deleteNow, role: .destructive) { deletingNow = note }
                    }
                    .accessibilityAction(named: Strings.Notes.deleteNow) { deletingNow = note }
                }
            }
            .frame(width: columnWidth)
            .padding(.horizontal, Tokens.Metrics.contentHorizontalPadding)
            .padding(.bottom, Tokens.Metrics.listBottomPadding)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            if !model.deletedNotes.isEmpty {
                HStack(spacing: Tokens.Metrics.unit * 3) {
                    Text(Strings.Notes.recentlyDeletedFooter)
                        .font(Tokens.Typography.caption)
                        .foregroundStyle(Tokens.Palette.inkQuiet)
                    Spacer(minLength: 0)
                    Button(role: .destructive) {
                        isEmptying = true
                    } label: {
                        Text(Strings.Notes.emptyRecentlyDeletedAction)
                            .font(Tokens.Typography.control)
                            .foregroundStyle(Tokens.Palette.danger)
                            .padding(.horizontal, Tokens.Metrics.pillSwitchPadding)
                            .frame(height: Tokens.Metrics.controlHeight)
                            .background(Capsule().fill(Tokens.Palette.danger.opacity(Tokens.Palette.dangerFillOpacity)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressableStyle())
                }
                .padding(.leading, Tokens.Metrics.floatingPadding)
                .padding(Tokens.Metrics.unit * 1.5)
                .glassSurface(Capsule())
                .frame(width: columnWidth)
                .padding(Tokens.Metrics.floatingPadding)
            }
        }
        .overlay {
            if model.deletedNotes.isEmpty {
                EmptyStateView(message: Strings.Notes.emptyRecentlyDeleted)
            }
        }
        .confirmationDialog(Strings.Notes.deleteNowTitle, isPresented: Binding(get: { deletingNow != nil }, set: { if !$0 { deletingNow = nil } })) {
            Button(Strings.Notes.deleteAction, role: .destructive) {
                if let deletingNow { model.deletePermanently(deletingNow.id) }
            }
        } message: {
            Text(Strings.Notes.cannotBeUndone)
        }
        .confirmationDialog(Strings.Notes.emptyRecentlyDeletedTitle, isPresented: $isEmptying) {
            Button(Strings.Notes.deleteAction, role: .destructive) { model.emptyRecentlyDeleted() }
        } message: {
            Text(Strings.Notes.cannotBeUndone)
        }
    }
}

/// A deleted note: its text, how long it has left, and Restore.
private struct DeletedNoteCard: View {
    let note: Note
    let daysLeft: Int
    let restore: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Metrics.unit * 3) {
            VStack(alignment: .leading, spacing: Tokens.Metrics.unit * 2) {
                Text(note.text)
                    .font(Tokens.Typography.note)
                    .foregroundStyle(Tokens.Palette.ink)
                    .lineLimit(Tokens.Metrics.rowLineLimit)
                Text(Strings.Notes.removesIn(daysLeft))
                    .font(Tokens.Typography.caption)
                    .foregroundStyle(Tokens.Palette.inkQuiet)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: restore) {
                Text(Strings.Notes.restore)
                    .font(Tokens.Typography.control)
                    .foregroundStyle(Tokens.Palette.ink)
                    .padding(.horizontal, Tokens.Metrics.pillSwitchPadding)
                    .frame(height: Tokens.Metrics.controlHeight)
                    .background(Capsule().fill(Tokens.Palette.badgeFill))
                    .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
        }
        .padding(Tokens.Metrics.cardPadding)
        .cardSurface(tint: nil, isSelected: false, isHovered: isHovered)
        .onHover { isHovered = $0 }
        .animation(Tokens.Motion.hover, value: isHovered)
    }
}
