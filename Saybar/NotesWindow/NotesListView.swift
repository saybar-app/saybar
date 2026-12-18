import SwiftUI

/// Notes newest first, grouped by day, as cards in a centred column on the scene.
/// Keyboard: arrows move between notes, Return opens or edits, Delete removes,
/// Escape closes the open note. Clicking empty space closes it too.
struct NotesListView: View {
    @Bindable var model: NotesModel
    let frames: NoteCardFrames
    /// The same whether or not the detail card is open, so opening it slides the column
    /// instead of re-wrapping every card.
    let columnWidth: CGFloat

    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let sections = model.sections
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Tokens.Metrics.cardSpacing) {
                    ForEach(sections) { section in
                        Text(section.title)
                            .font(Tokens.Typography.title)
                            .foregroundStyle(Tokens.Palette.ink)
                            .padding(.top, section.id == sections.first?.id ? 0 : Tokens.Metrics.dayHeaderTopPadding)
                            .padding(.bottom, Tokens.Metrics.dayHeaderBottomPadding)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(section.notes) { note in
                            card(for: note)
                        }
                    }
                }
                .frame(width: columnWidth)
                .padding(.horizontal, Tokens.Metrics.contentHorizontalPadding)
                .padding(.bottom, Tokens.Metrics.listBottomPadding)
                .frame(maxWidth: .infinity)
                // A new note drops in from the top.
                .animation(reduceMotion ? Tokens.Motion.fade : Tokens.Motion.cardArrival, value: sections.first?.notes.first?.id)
                .background {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { model.selectedNoteID = nil }
                }
            }
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onKeyPress(.upArrow) { handled { model.selectNeighbour(-1); reveal(proxy) } }
            .onKeyPress(.downArrow) { handled { model.selectNeighbour(1); reveal(proxy) } }
            .onKeyPress(.return) { handled { model.openOrEditSelection(); reveal(proxy) } }
            .onKeyPress(.escape) {
                guard model.selectedNoteID != nil else { return .ignored }
                return handled { model.selectedNoteID = nil }
            }
            .onKeyPress(.delete) { handled { model.deleteSelectedNote() } }
            .onKeyPress(.deleteForward) { handled { model.deleteSelectedNote() } }
        }
        .overlay {
            if model.visibleNotes.isEmpty {
                EmptyStateView(
                    message: model.emptyMessage,
                    shortcut: model.scope == .allNotes && !model.isSearching ? .voiceNote : nil,
                    pose: model.isSearching ? .idle : .asleep
                )
            }
        }
    }

    private func card(for note: Note) -> some View {
        NoteCard(
            note: note,
            categories: model.categories(of: note.id),
            isSelected: model.selectedNoteID == note.id
        ) {
            isFocused = true
            model.selectedNoteID = note.id
        }
        .id(note.id)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(NoteCardFrames.space)) } action: { frame in
            frames.frames[note.id] = frame
        }
        .contextMenu {
            Button(Strings.Notes.deleteNote, role: .destructive) {
                model.moveToRecentlyDeleted(note.id)
            }
        }
        .accessibilityAction(named: Strings.Notes.deleteNote) {
            model.moveToRecentlyDeleted(note.id)
        }
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
    }

    /// Keeps a note chosen from the keyboard in view. Clicks never scroll: the note is already there.
    private func reveal(_ proxy: ScrollViewProxy) {
        guard let id = model.selectedNoteID else { return }
        withAnimation(reduceMotion ? nil : Tokens.Motion.selectionMove) { proxy.scrollTo(id) }
    }

    private func handled(_ action: () -> Void) -> KeyPress.Result {
        action()
        return .handled
    }
}
