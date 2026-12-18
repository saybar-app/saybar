import SwiftUI

/// All Notes, Inbox, the categories with colour and count, and Recently Deleted.
struct SidebarView: View {
    let model: NotesModel

    @State private var renaming: Category?
    @State private var newName = ""
    @State private var isCreating = false
    @State private var deleting: Category?
    @State private var mergeOffer: (source: Category, target: Category)?

    /// Follows `model.scope` with its own animation, so the selection capsule slides without
    /// animating the notes that change with it.
    @State private var highlighted: NotesModel.Scope = .allNotes
    @Namespace private var selectionSpace
    @FocusState private var isFocused: Bool

    /// Every page in sidebar order, for the arrow keys.
    private var order: [NotesModel.Scope] {
        [.allNotes, .inbox] + model.categories.map { .category($0.id) } + [.recentlyDeleted]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Metrics.sidebarRowSpacing) {
                row(.allNotes, title: Strings.Notes.allNotes, count: model.count(.allNotes)) { symbol("tray.full") }
                row(.inbox, title: Strings.Toast.inbox, count: model.count(.inbox)) { symbol("tray") }
                Text(Strings.Notes.categories)
                    .font(Tokens.Typography.caption)
                    .foregroundStyle(Tokens.Palette.inkQuiet)
                    .padding(.leading, Tokens.Metrics.sidebarRowPadding)
                    .padding(.top, Tokens.Metrics.sidebarSectionGap)
                    .padding(.bottom, Tokens.Metrics.unit)
                    .accessibilityAddTraits(.isHeader)
                ForEach(model.categories) { category in
                    row(
                        .category(category.id),
                        title: category.displayName,
                        count: model.count(.category(category.id)),
                        tint: Tokens.Palette.category(category.colorIndex)
                    ) {
                        CategoryBead(colorIndex: category.colorIndex)
                    }
                    .contextMenu { menu(for: category) }
                }
                newCategoryButton
                    .padding(.top, Tokens.Metrics.unit)
                row(.recentlyDeleted, title: Strings.Notes.recentlyDeleted, count: model.deletedNotes.count) { symbol("trash") }
                    .padding(.top, Tokens.Metrics.sidebarSectionGap)
            }
            .padding(.horizontal, Tokens.Metrics.sidebarPadding)
            .padding(.vertical, Tokens.Metrics.unit * 2)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(.upArrow) { step(-1) }
        .onKeyPress(.downArrow) { step(1) }
        .onChange(of: model.scope, initial: true) { _, scope in
            withAnimation(Tokens.Motion.selectionMove) { highlighted = scope }
        }
        .alert(Strings.Notes.renameTitle, isPresented: isPresented($renaming)) {
            TextField(Strings.Toast.categoryNamePlaceholder, text: $newName)
            Button(Strings.Notes.renameAction) { rename() }
            Button(Strings.Notes.cancel, role: .cancel) {}
        }
        .alert(Strings.Toast.newCategory, isPresented: $isCreating) {
            TextField(Strings.Toast.categoryNamePlaceholder, text: $newName)
            Button(Strings.Notes.create) { model.createCategory(named: newName) }
            Button(Strings.Notes.cancel, role: .cancel) {}
        }
        .confirmationDialog(Strings.Notes.deleteCategoryTitle(deleting?.name ?? ""), isPresented: isPresented($deleting)) {
            Button(Strings.Notes.deleteAction, role: .destructive) {
                if let deleting { model.deleteCategory(deleting.id) }
            }
        } message: {
            Text(Strings.Notes.deleteCategoryMessage)
        }
        .alert(Strings.Notes.nameTakenTitle(mergeOffer?.target.name ?? ""), isPresented: isPresented($mergeOffer)) {
            Button(Strings.Notes.mergeAction) {
                if let mergeOffer { model.mergeCategory(mergeOffer.source.id, into: mergeOffer.target.id) }
            }
            Button(Strings.Notes.cancel, role: .cancel) {}
        } message: {
            Text(Strings.Notes.mergeMessage(mergeOffer?.source.name ?? "", mergeOffer?.target.name ?? ""))
        }
    }

    // MARK: Rows

    /// A 36-point row. The selected row sits on a soft capsule in its own category colour
    /// (neutral for the fixed pages), with ink text.
    private func row(
        _ scope: NotesModel.Scope,
        title: String,
        count: Int,
        tint: Color? = nil,
        @ViewBuilder icon: () -> some View
    ) -> some View {
        let isSelected = highlighted == scope
        return Button {
            isFocused = true
            model.scope = scope
        } label: {
            HStack(spacing: Tokens.Metrics.unit * 2.5) {
                icon()
                    .frame(width: Tokens.Metrics.sidebarIconWidth)
                Text(title)
                    .font(Tokens.Typography.name)
                    .foregroundStyle(Tokens.Palette.ink)
                    .lineLimit(1)
                Spacer(minLength: Tokens.Metrics.unit * 2)
                CountBadge(count: count)
            }
            .padding(.horizontal, Tokens.Metrics.sidebarRowPadding)
            .frame(height: Tokens.Metrics.sidebarRowHeight)
            .background {
                if isSelected {
                    Capsule()
                        .fill(tint.map { $0.opacity(Tokens.Palette.selectionTintOpacity) } ?? Tokens.Palette.selectionNeutral)
                        .matchedGeometryEffect(id: "selection", in: selectionSpace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(Strings.Notes.pageLabel(title, count: count))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(Tokens.Typography.name)
            .foregroundStyle(Tokens.Palette.inkQuiet)
    }

    private var newCategoryButton: some View {
        Button {
            newName = ""
            isCreating = true
        } label: {
            Label(Strings.Notes.newCategory, systemImage: "plus")
                .font(Tokens.Typography.control)
                .foregroundStyle(Tokens.Palette.inkQuiet)
                .frame(maxWidth: .infinity)
                .frame(height: Tokens.Metrics.sidebarRowHeight)
                .overlay {
                    Capsule().strokeBorder(
                        Tokens.Palette.inkQuiet,
                        style: StrokeStyle(lineWidth: Tokens.Metrics.dashedLineWidth, dash: Tokens.Metrics.dashPattern)
                    )
                }
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
    }

    private func step(_ offset: Int) -> KeyPress.Result {
        let pages = order
        guard let index = pages.firstIndex(of: model.scope) else { return .ignored }
        let next = min(max(index + offset, 0), pages.count - 1)
        model.scope = pages[next]
        return .handled
    }

    // MARK: Category menu

    @ViewBuilder
    private func menu(for category: Category) -> some View {
        Button(Strings.Notes.rename) {
            newName = category.name
            renaming = category
        }
        Menu(Strings.Notes.colour) {
            ForEach(Strings.Notes.colourNames.indices, id: \.self) { index in
                Button {
                    model.setColor(index, forCategory: category.id)
                } label: {
                    Label {
                        Text(Strings.Notes.colourNames[index])
                    } icon: {
                        Image(systemName: category.colorIndex == index ? "checkmark.circle.fill" : "circle.fill")
                            .foregroundStyle(Tokens.Palette.category(index))
                    }
                }
            }
        }
        Menu(Strings.Notes.mergeInto) {
            ForEach(model.categories.filter { $0.id != category.id }) { target in
                Button(target.displayName) { model.mergeCategory(category.id, into: target.id) }
            }
        }
        .disabled(model.categories.count < 2)
        Divider()
        Button(Strings.Notes.delete, role: .destructive) { deleting = category }
    }

    private func rename() {
        guard let renaming else { return }
        do {
            try model.renameCategory(renaming.id, to: newName)
        } catch let taken as CategoryNameTakenError {
            mergeOffer = (renaming, taken.existing)
        } catch {
            // Empty names are simply ignored.
        }
    }

    private func isPresented<T>(_ value: Binding<T?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}
