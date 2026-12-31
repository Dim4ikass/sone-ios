import SwiftUI

private struct PickedSongs: Identifiable {
    let id = UUID()
    let tracks: [String]
}

/// A screen with a list of songs, its search and order, and the choosing of several songs to play them or to add them
/// to a playlist.
struct SongCollectionScreen<Header: View, MenuItems: View>: View {
    @Environment(\.engine) private var audio
    @Environment(\.barHeight) private var barHeight
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager

    private let title: String
    private let ids: [String]
    private let isLoading: Bool
    private let symbolName: String
    private let orders: [ListOrder]
    private let emptyText: L10nKey
    private let allowsSwipes: Bool
    private let onDelete: ((Track) -> Void)?
    private let header: Header
    private let menuItems: MenuItems

    @State private var text = ""
    @State private var order: ListOrder
    /// Nil unless songs are being chosen.
    @State private var selection: Set<String>?
    /// The chosen songs while the playlist for them is asked for.
    @State private var picked: PickedSongs?
    @State private var memo = Memo<ArrangeKey, [String]>()

    /// - Parameters:
    ///   - ids: From new to old, unless `orders` begins with the original order.
    ///   - isLoading: The list is not known yet.
    ///   - orders: The first one is chosen at the beginning.
    ///   - header: Above the list, also when it is empty.
    ///   - menuItems: Further entries of the menu at the top right.
    init(
        title: String, ids: [String], isLoading: Bool = false, symbolName: String,
        orders: [ListOrder] = [.newest, .oldest, .title, .artist], emptyText: L10nKey = .categoryEmpty,
        allowsSwipes: Bool = false, onDelete: ((Track) -> Void)? = nil,
        @ViewBuilder header: () -> Header, @ViewBuilder menuItems: () -> MenuItems
    ) {
        self.title = title
        self.ids = ids
        self.isLoading = isLoading
        self.symbolName = symbolName
        self.orders = orders
        self.emptyText = emptyText
        self.allowsSwipes = allowsSwipes
        self.onDelete = onDelete
        self.header = header()
        self.menuItems = menuItems()
        _order = State(initialValue: orders[0])
    }

    var body: some View {
        ScreenScaffold(title: title) {
            header
            list
        }
        .modifier(SongIndex(order: order, ids: order == .title || order == .artist ? arranged(matching: text) : []))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { corner }
        }
        .environment(\.barHeight, barHeight + (selection == nil ? 0 : 72))
        .overlay(alignment: .bottom) {
            if let selection { bar(selection) }
        }
        .animation(Motion.smooth, value: selection == nil)
        .sheet(item: $picked) { picked in
            PlaylistPickerSheet(tracks: picked.tracks) { selection = nil }
                .tint(theme.accent(for: colorScheme))
        }
        // A sync or a new scan can take songs away while they are chosen.
        .onChange(of: ids) { _, ids in
            if ids.isEmpty { selection = nil } else { selection?.formIntersection(ids) }
        }
    }

    @ViewBuilder
    private var list: some View {
        if isLoading {
            LoadingRows()
        } else if ids.isEmpty {
            EmptyStateView(symbolName: symbolName, title: localization[.emptyList], text: localization[emptyText])
        } else {
            let shown = arranged(matching: text)
            VStack(alignment: .leading, spacing: Metrics.margin) {
                ListPlaybackActions { library.queue(shown) }
                    .disabled(shown.isEmpty)
                ListTools(text: $text, order: $order, orders: orders)
                if shown.isEmpty {
                    NothingFound()
                } else {
                    SongRows(
                        ids: shown, allowsSwipes: allowsSwipes, selection: selection,
                        onSelect: select, onDelete: onDelete
                    )
                    .padding(.trailing, (order == .artist || order == .title) && shown.count >= 16 ? 12 : 0)
                }
            }
        }
    }

    /// The button at the top right: the menu, or the end of choosing.
    @ViewBuilder
    private var corner: some View {
        if selection != nil {
            Button(localization[.done]) { selection = nil }.fontWeight(.semibold)
        } else {
            Menu {
                Button { selection = [] } label: {
                    Label(localization[.selectTracks], systemImage: "checkmark.circle")
                }
                .disabled(ids.isEmpty)
                menuItems
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 32, height: Metrics.touchTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(localization[.more])
        }
    }

    private func bar(_ selection: Set<String>) -> some View {
        let shown = arranged(matching: text)
        return SongSelectionBar(
            count: selection.count,
            isAll: SongChoice.isAll(selection, shown: shown),
            isFiltered: shown.count < ids.count,
            canChooseAll: !shown.isEmpty,
            canPlay: selection.contains { library.data.items[$0]?.playable != nil },
            addTitle: .addToPlaylist,
            onAll: { self.selection = SongChoice.toggledAll(selection, shown: shown) },
            onPlay: play,
            onAdd: { picked = PickedSongs(tracks: chosen) }
        )
        .padding(.horizontal, Metrics.margin)
        .padding(.bottom, barHeight + 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    // MARK: - Songs

    private func arranged(matching text: String) -> [String] {
        memo(ArrangeKey(revision: library.revision, order: order, text: text, ids: ids)) {
            library.arrange(ids, by: order, matching: text)
        }
    }

    /// In the order of the screen, also those that the search hides at the moment. Only made when the user asks for
    /// them. Only the chosen ones are sorted, which leaves their order as it is and costs less in a long list. It does
    /// not touch the memo of the list.
    private var chosen: [String] {
        guard let selection else { return [] }
        return library.arrange(ids.filter(selection.contains), by: order, matching: "")
    }

    private func select(_ track: String) {
        if selection == nil {
            selection = [track]
        } else if selection?.remove(track) == nil {
            selection?.insert(track)
        }
    }

    private func play() {
        let queue = library.queue(chosen)
        guard let audio, let first = queue.first else { return }
        audio.play(first, in: queue)
        selection = nil
    }
}
