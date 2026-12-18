import SwiftUI

/// The small list that opens from the toast's chip: Inbox, every category, and "New Category".
struct CategoryPicker: View {
    /// `nil` means Inbox.
    let current: UUID?
    let categories: [Category]
    let onPick: (UUID?) -> Void
    let onCreate: (String) -> Void

    @State private var isNaming = false
    @State private var name = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Metrics.unit) {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Metrics.pickerRowSpacing) {
                    PickerRow(title: Strings.Toast.inbox, dot: Tokens.Palette.inkQuiet, isSelected: current == nil) {
                        onPick(nil)
                    }
                    ForEach(categories) { category in
                        PickerRow(title: category.displayName, dot: Tokens.Palette.category(category.colorIndex), isSelected: current == category.id) {
                            onPick(category.id)
                        }
                    }
                }
            }
            .frame(maxHeight: Tokens.Metrics.pickerMaxHeight)
            .fixedSize(horizontal: false, vertical: true)

            Divider()

            if isNaming {
                TextField(Strings.Toast.categoryNamePlaceholder, text: $name)
                    .textFieldStyle(.plain)
                    .font(Tokens.Typography.control)
                    .foregroundStyle(Tokens.Palette.ink)
                    .focused($nameFocused)
                    .onSubmit(create)
                    .onExitCommand { isNaming = false }
                    .padding(.horizontal, Tokens.Metrics.unit * 2)
                    .frame(height: Tokens.Metrics.pickerRowHeight)
                    .onAppear { nameFocused = true }
            } else {
                PickerRow(title: Strings.Toast.newCategory, symbol: "plus", isSelected: false) {
                    isNaming = true
                }
            }
        }
        .padding(Tokens.Metrics.pickerPadding)
        .frame(width: Tokens.Metrics.pickerWidth)
    }

    private func create() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onCreate(trimmed)
    }
}

private struct PickerRow: View {
    let title: String
    var dot: Color?
    var symbol: String?
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Metrics.unit * 2) {
                if let dot {
                    Circle()
                        .fill(dot)
                        .frame(width: Tokens.Metrics.chipDot, height: Tokens.Metrics.chipDot)
                }
                if let symbol {
                    Image(systemName: symbol)
                        .font(Tokens.Typography.caption)
                        .foregroundStyle(Tokens.Palette.inkQuiet)
                }
                Text(title)
                    .font(Tokens.Typography.control)
                    .foregroundStyle(Tokens.Palette.ink)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(Tokens.Typography.caption)
                        .foregroundStyle(Tokens.Palette.accent)
                }
            }
            .padding(.horizontal, Tokens.Metrics.unit * 2)
            .frame(height: Tokens.Metrics.pickerRowHeight)
            .background(
                RoundedRectangle(cornerRadius: Tokens.Metrics.pickerRowRadius, style: .continuous)
                    .fill(isHovered ? Tokens.Palette.hairline : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(hoverShape: Rectangle(), pressedScale: Tokens.Motion.cardPressScale))
        .onHoverAlways { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
