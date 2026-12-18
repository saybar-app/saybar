import SwiftUI

/// A small category label for lists: colour dot plus name, so colour never carries meaning alone.
struct CategoryTag: View {
    let name: String
    let colorIndex: Int?

    var body: some View {
        HStack(spacing: Tokens.Metrics.unit) {
            Circle()
                .fill(colorIndex.map(Tokens.Palette.category) ?? Tokens.Palette.inkQuiet)
                .frame(width: Tokens.Metrics.tagDot, height: Tokens.Metrics.tagDot)
            Text(name)
                .font(Tokens.Typography.caption)
                .foregroundStyle(Tokens.Palette.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, Tokens.Metrics.tagHorizontalPadding)
        .frame(height: Tokens.Metrics.tagHeight)
        .background(Capsule().fill(Tokens.Palette.hairline))
    }
}

extension CategoryTag {
    init(_ category: Category) {
        self.init(name: category.displayName, colorIndex: category.colorIndex)
    }
}
