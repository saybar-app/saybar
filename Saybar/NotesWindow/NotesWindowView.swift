import SwiftUI

/// The main window: the scene behind everything, a glass sidebar, the
/// page's big title over the notes, and the open note as a floating glass card. The toolbar
/// holds only search and the List / Graph switch.
struct NotesWindowView: View {
    @Bindable var model: NotesModel

    @FocusState private var isSearchFocused: Bool
    @State private var cardFrames = NoteCardFrames()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var showsDetail: Bool {
        model.selectedNote != nil && model.scope != .recentlyDeleted
    }

    /// Room the list leaves on the right while the detail card is open, so the column re-centres
    /// beside it rather than under it.
    private var detailReserve: CGFloat {
        showsDetail && model.mode == .list ? Tokens.Metrics.detailCardWidth + Tokens.Metrics.detailCardInset : 0
    }

    /// The list's column: up to 720 points, and narrow enough to sit beside the detail card. It
    /// doesn't change when the card opens, so the column only slides (no text re-wraps mid-animation).
    private func columnWidth(in width: CGFloat) -> CGFloat {
        let besideCard = width - Tokens.Metrics.detailCardWidth - Tokens.Metrics.detailCardInset - 2 * Tokens.Metrics.contentHorizontalPadding
        return min(Tokens.Metrics.listColumnMaxWidth, max(Tokens.Metrics.listColumnMinWidth, besideCard))
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(model: model)
                .navigationSplitViewColumnWidth(
                    min: Tokens.Metrics.sidebarMinWidth,
                    ideal: Tokens.Metrics.sidebarIdealWidth,
                    max: Tokens.Metrics.sidebarMaxWidth
                )
        } detail: {
            GeometryReader { proxy in
                ZStack(alignment: .topTrailing) {
                    let column = columnWidth(in: proxy.size.width)
                    VStack(alignment: .leading, spacing: 0) {
                        header(column: column)
                        content(column: column)
                    }
                    .padding(.trailing, detailReserve)

                    if showsDetail, let note = model.selectedNote {
                        NoteDetailCard(model: model, note: note)
                            .frame(width: Tokens.Metrics.detailCardWidth)
                            .padding(Tokens.Metrics.detailCardInset)
                            .transition(detailTransition(in: proxy.size))
                    }
                }
                .animation(reduceMotion ? Tokens.Motion.fade : Tokens.Motion.detailRise, value: showsDetail)
            }
            .coordinateSpace(.named(NoteCardFrames.space))
            .background {
                // It runs under the floating sidebar too, so the sidebar's glass picks it up.
                SceneBackdrop(categories: model.sceneCategories, focus: model.sceneFocus)
            }
            .background {
                ToolbarEdgeRemover(token: "\(model.mode)-\(model.scope)-\(showsDetail)")
            }
        }
        .navigationTitle(model.title)
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .searchable(text: $model.searchText, placement: .toolbar, prompt: Text(Strings.Notes.searchPrompt))
        .searchFocused($isSearchFocused)
        .toolbar {
            ToolbarItem(placement: .principal) {
                PillSwitch(selection: $model.mode, options: [
                    .init(value: .list, title: Strings.Notes.list),
                    .init(value: .graph, title: Strings.Notes.graph),
                ])
            }
            // The switch is its own interactive glass; the toolbar's shared glass would put glass on glass.
            .sharedBackgroundVisibility(.hidden)
            if model.mode == .graph {
                ToolbarItem {
                    Toggle(isOn: $model.showsAllSuggestions) {
                        Label(Strings.Notes.showAllSuggestions, systemImage: "point.3.connected.trianglepath.dotted")
                    }
                    .toggleStyle(.button)
                    .help(Strings.Notes.showAllSuggestions)
                }
            }
        }
        .background {
            // Command-F moves to search.
            Button("") { isSearchFocused = true }
                .keyboardShortcut("f", modifiers: .command)
                .hidden()
        }
        .onAppear { model.reloadIfNeeded() }
        .onChange(of: model.store.revision) { model.reloadIfNeeded() }
    }

    /// The big title lines up with the list's column, or sits top-left over the graph.
    @ViewBuilder
    private func header(column: CGFloat) -> some View {
        let title = ContentHeader(title: model.title, count: model.headerCount)
        if model.mode == .list || model.scope == .recentlyDeleted {
            title
                .frame(width: column + 2 * Tokens.Metrics.contentHorizontalPadding)
                .frame(maxWidth: .infinity)
        } else {
            title
        }
    }

    @ViewBuilder
    private func content(column: CGFloat) -> some View {
        if model.scope == .recentlyDeleted && !model.isSearching {
            RecentlyDeletedView(model: model, columnWidth: column)
        } else if model.mode == .graph {
            if model.visibleNotes.isEmpty {
                EmptyStateView(message: model.emptyMessage, pose: model.isSearching ? .idle : .asleep)
            } else {
                GraphCanvas(model: model)
            }
        } else {
            NotesListView(model: model, frames: cardFrames, columnWidth: column)
        }
    }

    /// The card grows out of the note it shows, or simply fades in from the graph.
    private func detailTransition(in size: CGSize) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let inset = Tokens.Metrics.detailCardInset
        let card = CGRect(
            x: size.width - inset - Tokens.Metrics.detailCardWidth,
            y: inset,
            width: Tokens.Metrics.detailCardWidth,
            height: size.height - 2 * inset
        )
        let source = model.mode == .list ? model.selectedNoteID.flatMap { cardFrames.frames[$0] } : nil
        return .rise(from: source, into: card)
    }
}
