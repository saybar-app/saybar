import SwiftUI

/// The open note inside the floating card: the text, editable and sized to it; its
/// categories; when it was made; what it relates to; and Delete.
struct NoteDetailView: View {
    let model: NotesModel
    let note: Note

    @State private var text: String
    @State private var saveTask: Task<Void, Never>?
    @FocusState private var isEditing: Bool

    init(model: NotesModel, note: Note) {
        self.model = model
        self.note = note
        _text = State(initialValue: note.text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Metrics.floatingPadding) {
            HStack(alignment: .top) {
                editor
                closeButton
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Metrics.floatingPadding) {
                    CategoryChipsEditor(model: model, noteID: note.id)
                    Text(Strings.Notes.created(note.createdAt))
                        .font(Tokens.Typography.caption)
                        .foregroundStyle(Tokens.Palette.inkQuiet)
                    RelatedListView(model: model, noteID: note.id)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            deleteButton
        }
        .padding(Tokens.Metrics.floatingPadding)
        .onChange(of: model.editRequest) { isEditing = true }
        .onDisappear(perform: saveNow)
    }

    /// A text editor that grows with the note: a hidden copy of the text sets its height.
    private var editor: some View {
        ZStack(alignment: .topLeading) {
            Text(text + "\n")
                .font(Tokens.Typography.noteLarge)
                .padding(Tokens.Metrics.editorTextInset)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hidden()
            TextEditor(text: $text)
                .font(Tokens.Typography.noteLarge)
                .foregroundStyle(Tokens.Palette.ink)
                .scrollContentBackground(.hidden)
                .focused($isEditing)
                .accessibilityLabel(Strings.Capture.fieldLabel)
                .onChange(of: text) { _, newText in scheduleSave(newText) }
        }
        .frame(minHeight: Tokens.Metrics.editorMinHeight, maxHeight: Tokens.Metrics.editorMaxHeight)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var closeButton: some View {
        Button {
            model.selectedNoteID = nil
        } label: {
            Image(systemName: "xmark")
                .font(Tokens.Typography.caption)
                .foregroundStyle(Tokens.Palette.inkQuiet)
                .frame(width: Tokens.Metrics.closeControlSize, height: Tokens.Metrics.closeControlSize)
                .background(Circle().fill(Tokens.Palette.badgeFill))
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle(hoverShape: Circle()))
        .accessibilityLabel(Strings.Notes.closeNote)
        .help(Strings.Notes.closeNote)
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            saveNow()
            model.moveToRecentlyDeleted(note.id)
        } label: {
            Label(Strings.Notes.deleteNote, systemImage: "trash")
                .font(Tokens.Typography.control)
                .foregroundStyle(Tokens.Palette.danger)
                .frame(maxWidth: .infinity)
                .frame(height: Tokens.Metrics.controlHeight)
                .background(Capsule().fill(Tokens.Palette.danger.opacity(Tokens.Palette.dangerFillOpacity)))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .help(Strings.Notes.deleteNote)
    }

    private func scheduleSave(_ newText: String) {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .seconds(Tokens.Timing.editSaveDelay))
            guard !Task.isCancelled else { return }
            save(newText)
        }
    }

    private func saveNow() {
        saveTask?.cancel()
        save(text)
    }

    private func save(_ newText: String) {
        let trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        // An emptied note keeps its last words; deleting is a separate, deliberate action.
        guard !trimmed.isEmpty else { return }
        model.saveText(newText, for: note.id)
    }
}

/// The note's categories as removable chips, plus a menu to add one.
struct CategoryChipsEditor: View {
    let model: NotesModel
    let noteID: UUID

    @State private var isCreating = false
    @State private var newName = ""

    var body: some View {
        let current = model.categories(of: noteID)
        FlowLayout(spacing: Tokens.Metrics.unit * 1.5) {
            if current.isEmpty {
                CategoryTag(name: Strings.Toast.inbox, colorIndex: nil)
            }
            ForEach(current) { category in
                HStack(spacing: Tokens.Metrics.unit) {
                    CategoryTag(category)
                    Button {
                        model.removeCategory(category.id, from: noteID)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Tokens.Palette.inkQuiet)
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressableStyle(hoverShape: Circle()))
                    .accessibilityLabel(Strings.Notes.removeCategory(category.name))
                    .help(Strings.Notes.removeCategory(category.name))
                }
            }
            Menu {
                ForEach(model.categories.filter { candidate in !current.contains { $0.id == candidate.id } }) { category in
                    Button(category.displayName) { model.addCategory(category.id, to: noteID) }
                }
                Divider()
                Button(Strings.Notes.newCategory) {
                    newName = ""
                    isCreating = true
                }
            } label: {
                Label(Strings.Notes.addCategory, systemImage: "plus")
                    .font(Tokens.Typography.caption)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .alert(Strings.Toast.newCategory, isPresented: $isCreating) {
            TextField(Strings.Toast.categoryNamePlaceholder, text: $newName)
            Button(Strings.Notes.create) { model.createCategory(named: newName, addingTo: noteID) }
            Button(Strings.Notes.cancel, role: .cancel) {}
        }
    }
}

/// Related notes as small cards with a category bead, one line of the note and why it's related.
/// Clicking one opens it; suggestions can be confirmed and any link removed.
struct RelatedListView: View {
    let model: NotesModel
    let noteID: UUID

    var body: some View {
        let items = model.related(to: noteID)
        VStack(alignment: .leading, spacing: Tokens.Metrics.unit * 2) {
            Text(Strings.Notes.related)
                .font(Tokens.Typography.name)
                .foregroundStyle(Tokens.Palette.ink)
                .accessibilityAddTraits(.isHeader)
            if items.isEmpty {
                Text(Strings.Notes.noRelated)
                    .font(Tokens.Typography.caption)
                    .foregroundStyle(Tokens.Palette.inkQuiet)
            }
            ForEach(items) { item in
                row(item)
            }
        }
    }

    private func row(_ item: NotesModel.RelatedItem) -> some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Metrics.relatedCardRadius, style: .continuous)
        return HStack(spacing: Tokens.Metrics.unit * 2) {
            Button {
                model.reveal(item.note.id)
            } label: {
                VStack(alignment: .leading, spacing: Tokens.Metrics.unit) {
                    HStack(spacing: Tokens.Metrics.unit * 2) {
                        if let category = item.category {
                            CategoryBead(colorIndex: category.colorIndex)
                        }
                        Text(RelatedNotes.title(of: item.note.text))
                            .font(Tokens.Typography.control)
                            .foregroundStyle(Tokens.Palette.ink)
                            .lineLimit(1)
                    }
                    Text(item.reason)
                        .font(Tokens.Typography.caption)
                        .foregroundStyle(Tokens.Palette.inkQuiet)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(shape)
            }
            .buttonStyle(PressableStyle(hoverShape: shape))
            .accessibilityLabel(Strings.Notes.relatedLabel(item.note.text, category: item.category?.displayName, reason: item.reason))

            if item.isSuggestion {
                iconButton(Strings.Notes.confirm, symbol: "checkmark.circle") {
                    model.confirmLink(between: noteID, and: item.note.id)
                }
            }
            iconButton(Strings.Notes.remove, symbol: "xmark.circle") {
                model.removeLink(between: noteID, and: item.note.id)
            }
        }
        .padding(Tokens.Metrics.relatedCardPadding)
        .background(shape.fill(Tokens.Palette.badgeFill))
    }

    private func iconButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(Tokens.Typography.name)
                .frame(width: Tokens.Metrics.closeControlSize, height: Tokens.Metrics.closeControlSize)
                .foregroundStyle(Tokens.Palette.inkQuiet)
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle(hoverShape: Circle()))
        .accessibilityLabel(title)
        .help(title)
    }
}
