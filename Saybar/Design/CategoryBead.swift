import SwiftUI

/// A category's colour as a small glowing bead.
struct CategoryBead: View {
    let colorIndex: Int

    var body: some View {
        let color = Tokens.Palette.category(colorIndex)
        Circle()
            .fill(color)
            .frame(width: Tokens.Metrics.beadSize, height: Tokens.Metrics.beadSize)
            .shadow(color: color, radius: Tokens.Metrics.beadGlowRadius)
            .accessibilityHidden(true)
    }
}

/// A count in a small capsule.
struct CountBadge: View {
    let count: Int

    var body: some View {
        Text(count, format: .number)
            .font(Tokens.Typography.caption)
            .monospacedDigit()
            .foregroundStyle(Tokens.Palette.inkQuiet)
            .padding(.horizontal, Tokens.Metrics.badgeHorizontalPadding)
            .frame(minWidth: Tokens.Metrics.badgeHeight, minHeight: Tokens.Metrics.badgeHeight)
            .background(Capsule().fill(Tokens.Palette.badgeFill))
    }
}

/// The big title at the top of the content: the page's name and a quiet count.
struct ContentHeader: View {
    let title: String
    let count: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Metrics.unit * 3) {
            Text(title)
                .font(Tokens.Typography.display)
                .foregroundStyle(Tokens.Palette.ink)
                .lineLimit(1)
            Text(count, format: .number)
                .font(Tokens.Typography.title)
                .monospacedDigit()
                .foregroundStyle(Tokens.Palette.inkOnSceneQuiet)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.Metrics.contentHorizontalPadding)
        .padding(.top, Tokens.Metrics.headerTopPadding)
        .padding(.bottom, Tokens.Metrics.headerBottomPadding)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
