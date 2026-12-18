import SwiftUI

/// One toast: category chip and controls, the note, an optional related line,
/// and a draining progress bar along the bottom edge.
struct ToastView: View {
    let item: ToastItem
    let center: ToastCenter
    /// The screen edge the toast sits against; swiping toward it dismisses.
    let edge: HorizontalEdge

    @State private var dragOffset: CGFloat = 0
    @State private var showsPicker = false
    @State private var categories: [Category] = []

    private var edgeSign: CGFloat { edge == .trailing ? 1 : -1 }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Metrics.toastRowSpacing) {
            HStack(spacing: Tokens.Metrics.unit * 2) {
                if item.isNote { chip }
                if let action = item.action {
                    Button(action.title) {
                        action.perform()
                        center.dismiss(item.id)
                    }
                    .buttonStyle(AccentPillButtonStyle())
                }
                Spacer(minLength: Tokens.Metrics.unit * 2)
                if item.isNote {
                    Button {
                        center.undo(item.id)
                    } label: {
                        Text(Strings.Toast.undo)
                            .font(Tokens.Typography.control)
                            .foregroundStyle(Tokens.Palette.inkQuiet)
                            .padding(.horizontal, Tokens.Metrics.chipHorizontalPadding)
                            .frame(height: Tokens.Metrics.chipHeight)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressableStyle(tracksHoverWhenInactive: true))
                }
                closeButton
            }

            Text(item.text)
                .font(Tokens.Typography.note)
                .foregroundStyle(Tokens.Palette.ink)
                .lineLimit(3)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

            if let related = item.related {
                Button {
                    center.openNote(related.noteID)
                } label: {
                    Text(Strings.Toast.relatedTo(related.text, related.categoryName))
                        .font(Tokens.Typography.caption)
                        .foregroundStyle(Tokens.Palette.inkQuiet)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.vertical, Tokens.Metrics.unit / 2)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle(hoverShape: RoundedRectangle(cornerRadius: Tokens.Metrics.pickerRowRadius, style: .continuous), tracksHoverWhenInactive: true))
            }
        }
        .padding(Tokens.Metrics.floatingPadding)
        .padding(.bottom, Tokens.Metrics.progressBarHeight)
        .frame(width: Tokens.Metrics.toastWidth, alignment: .leading)
        .overlay(alignment: .bottom) {
            ToastProgressBar(timer: item.timer)
        }
        .floatingSurface(interactive: true)
        .onHoverAlways { inside in
            if inside {
                center.pause(item.id, for: .hover)
            } else {
                center.resume(item.id, for: .hover)
            }
        }
        .offset(x: dragOffset)
        .gesture(swipeToDismiss)
        .accessibilityElement(children: .contain)
    }

    // MARK: Parts

    private var chip: some View {
        Button {
            categories = center.categories()
            showsPicker = true
        } label: {
            CategoryChip(state: item.chip)
        }
        .buttonStyle(PressableStyle(tracksHoverWhenInactive: true))
        .help(Strings.Toast.changeCategory)
        .accessibilityLabel(Strings.Toast.filedUnder(item.chip.name))
        .accessibilityHint(Strings.Toast.changeCategory)
        .popover(isPresented: $showsPicker, arrowEdge: .top) {
            CategoryPicker(
                current: item.chip.categoryID,
                categories: categories,
                onPick: { categoryID in
                    showsPicker = false
                    center.refile(item.id, to: categoryID)
                },
                onCreate: { name in
                    showsPicker = false
                    center.createCategory(item.id, named: name)
                }
            )
        }
        .onChange(of: showsPicker) { _, isOpen in
            if isOpen {
                center.pause(item.id, for: .picker)
            } else {
                center.resume(item.id, for: .picker)
            }
        }
    }

    private var closeButton: some View {
        Button {
            center.dismiss(item.id)
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: Tokens.Metrics.closeGlyphSize, weight: .bold))
                .foregroundStyle(Tokens.Palette.inkQuiet)
                .frame(width: Tokens.Metrics.closeControlSize, height: Tokens.Metrics.closeControlSize)
                .background(Circle().fill(Tokens.Palette.hairline))
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle(hoverShape: Circle(), tracksHoverWhenInactive: true))
        .accessibilityLabel(Strings.Toast.dismiss)
    }

    // MARK: Swipe

    private var swipeToDismiss: some Gesture {
        DragGesture(minimumDistance: Tokens.Metrics.swipeMinimumDistance, coordinateSpace: .global)
            .onChanged { value in
                center.pause(item.id, for: .drag)
                let toward = value.translation.width * edgeSign
                // Follows the pointer toward the edge; resists the other way.
                dragOffset = edgeSign * (toward > 0 ? toward : toward * Tokens.Metrics.swipeResistance)
            }
            .onEnded { value in
                let distance = value.translation.width * edgeSign
                let predicted = value.predictedEndTranslation.width * edgeSign
                if distance > Tokens.Metrics.swipeDismissDistance || predicted > Tokens.Metrics.swipePredictedDistance {
                    let offscreen = Tokens.Metrics.toastWidth + Tokens.Metrics.toastEdgeInset + Tokens.Metrics.shadowMargin
                    withAnimation(Tokens.Motion.leave) {
                        dragOffset = edgeSign * offscreen
                    } completion: {
                        center.dismiss(item.id)
                    }
                } else {
                    withAnimation(Tokens.Motion.settle) { dragOffset = 0 }
                    center.resume(item.id, for: .drag)
                }
            }
    }
}

/// Primary action on a toast: accent fill, accent ink text, with hover and press.
struct AccentPillButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(action: configuration.trigger) {
            configuration.label
                .font(Tokens.Typography.name)
                .foregroundStyle(Tokens.Palette.accentInk)
                .padding(.horizontal, Tokens.Metrics.actionButtonHorizontalPadding)
                .frame(height: Tokens.Metrics.chipHeight)
                .background(Capsule().fill(Tokens.Palette.accent))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle(tracksHoverWhenInactive: true))
    }
}
