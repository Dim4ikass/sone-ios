import SwiftUI

struct PlaylistScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.engine) private var audio
    @Environment(\.barHeight) private var barHeight
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    private enum Sheet: Identifiable, Hashable {
        case add, edit, reorder, duplicates
        /// The chosen songs, in the order of the screen.
        case copy([String])
        var id: Self { self }
    }

    let id: String

    @State private var text = ""
    @EnvironmentObject private var orders: PlaylistOrders
    private var order: ListOrder { orders[playlist: id] }
    /// Nil unless songs are being chosen.
    @State private var selection: Set<String>?
    @State private var sheet: Sheet?
    @State private var matchCount = 0
    @State private var dialogs = PlaylistDialogs()
    @StateObject private var results = SongCollectionResults()
    @State private var songIDs = Memo<[PlaylistEntry], [String]>()

    init(id: String) {
        self.id = id
    }

    var body: some View {
        let list = library.playlist(id)
        let entries = list?.entries ?? []
        let ids = songIDs(entries) { entries.map(\.trackID) }
        let query = StudioCollectionQuery.collection(library, ids: ids, playlistID: id, text: text, order: order)
        let ready = query.canUseResults(from: results.answered)
        ScreenScaffold(title: list?.title ?? localization[.playlists]) {
            if let list { content(list, ids: ids, ready: ready) }
        }
        .modifier(LibraryIndex(display: results.display))
        .task(id: query) { _ = await results.load(query, list: list, snapshot: library.data) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { corner(list) }
        }
        .environment(\.barHeight, barHeight + (selection == nil ? 0 : 72))
        .overlay(alignment: .bottom) {
            if let selection, let list { bar(selection, of: list).disabled(!ready) }
        }
        .animation(Motion.smooth, value: selection == nil)
        // A sync can take songs away while they are chosen.
        .onChange(of: ids) { _, updated in
            guard selection != nil else { return }
            if updated.isEmpty {
                selection = nil
            } else {
                selection?.formIntersection(updated)
            }
        }
        .task(id: list?.entries) {
            guard (list?.entries.count ?? 0) > 1 else { matchCount = 0; return }
            // Let the page settle before scanning. Do not query on each search keystroke.
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            let matches = try? await library.db.playlistMatches(id)
            if !Task.isCancelled { matchCount = matches?.count ?? 0 }
        }
        .playlistDialogs($dialogs) { dismiss() }
        .sheet(item: $sheet) { sheet in
            page(sheet).tint(theme.accent(for: colorScheme))
        }
    }

    @ViewBuilder
    private func content(_ list: LibraryPlaylist, ids: [String], ready: Bool) -> some View {
        let shown = results.songs.visible
        PlaylistHeader(list: list, ids: ids, queue: ready ? results.songs.queue : []) { sheet = .add }
        if matchCount > 0 && selection == nil && text.isEmpty {
            Button(action: removeDuplicates) {
                HStack(spacing: Metrics.gap) {
                    Label(localization[.reviewMatches], systemImage: "square.on.square.dashed")
                    Spacer(minLength: 0)
                    Text(String(matchCount)).monospacedDigit()
                    Image(systemName: "chevron.right")
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
        }
        if list.entries.isEmpty {
            EmptyStateView(
                symbolName: "music.note.list",
                title: localization[.emptyList],
                text: localization[.playlistEmptyHint]
            )
        } else {
            VStack(alignment: .leading, spacing: Metrics.margin) {
                ListTools(text: $text, order: $orders[playlist: id], orders: ListOrder.allCases)
                if results.answered == nil {
                    LoadingRows()
                } else if shown.isEmpty {
                    NothingFound()
                } else {
                    SongRows(
                        songs: results.songs, allowsSwipes: true, selection: selection,
                        onSelect: select, onRemove: { remove([$0]) }
                    )
                    .disabled(!ready)
                    .padding(.trailing, (order == .artist || order == .title) && shown.count >= 16 ? 12 : 0)
                }
            }
        }
        if selection == nil, text.allSatisfy(\.isWhitespace) {
            PlaylistSuggestionsSection(
                playlistID: id, playlistTitle: list.title, hasTracks: !list.entries.isEmpty
            )
        }
    }

    /// The button at the top right: the menu, or the end of choosing.
    @ViewBuilder
    private func corner(_ list: LibraryPlaylist?) -> some View {
        if selection != nil {
            Button(localization[.done]) { selection = nil }.fontWeight(.semibold)
        } else if let list {
            Menu {
                Button { sheet = .edit } label: { Label(localization[.editPlaylist], systemImage: "pencil") }
                PinButton(pin: Pin(list))
                StartPinButton(.playlist(list.id))
                Button { sheet = .reorder } label: {
                    Label(localization[.reorderTracks], systemImage: "arrow.up.arrow.down")
                }
                .disabled(list.entries.count < 2)
                Button { selection = [] } label: {
                    Label(localization[.selectTracks], systemImage: "checkmark.circle")
                }
                .disabled(list.entries.isEmpty)
                Button(action: removeDuplicates) {
                    Label(localization[.reviewMatches], systemImage: "square.on.square.dashed")
                }
                .disabled(list.entries.count < 2)
                Button(role: .destructive) { dialogs.delete(list) } label: {
                    Label(localization[.deletePlaylist], systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 32, height: Metrics.touchTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(localization[.more])
        }
    }

    private func bar(_ selection: Set<String>, of list: LibraryPlaylist) -> some View {
        let shown = results.songs.visible
        return SongSelectionBar(
            count: selection.count,
            isAll: SongChoice.isAll(selection, shown: shown),
            isFiltered: shown.count < list.entries.count,
            canChooseAll: !shown.isEmpty,
            hiddenCount: SongChoice.hidden(selection, shown: shown),
            canPlay: selection.contains { library.data.items[$0]?.playable != nil },
            addTitle: .addToOtherPlaylist,
            onAll: { self.selection = SongChoice.toggledAll(selection, shown: shown) },
            onPlay: playChosen,
            onAdd: { sheet = .copy(results.chosen(selection)) },
            onRemove: { remove(selection) }
        )
        .padding(.horizontal, Metrics.margin)
        .padding(.bottom, barHeight + 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    @ViewBuilder
    private func page(_ sheet: Sheet) -> some View {
        switch sheet {
        case .add:
            AddTracksSheet(playlistID: id)
        case .edit:
            if let list = library.playlist(id) { PlaylistEditSheet(list: list) }
        case .reorder:
            // The new order is the original one, so it has to be seen.
            ReorderSheet(playlistID: id) { orders[playlist: id] = .original }
        case .copy(let tracks):
            PlaylistPickerSheet(tracks: tracks, excluded: id) { selection = nil }
        case .duplicates:
            DuplicateReview(playlistID: id)
        }
    }

    // MARK: - Songs

    private func playChosen() {
        let queue = library.queue(results.chosen(selection), playlistID: id)
        guard let audio, let first = queue.first else { return }
        audio.play(first, in: queue)
        selection = nil
    }

    private func select(_ track: String) {
        var chosen = selection ?? []
        if chosen.remove(track) == nil { chosen.insert(track) }
        selection = chosen
    }

    private func removeDuplicates() {
        sheet = .duplicates
    }

    private func remove(_ tracks: Set<String>) {
        guard !tracks.isEmpty else { return }
        Task {
            if await library.remove(tracks, fromPlaylist: id) { selection = nil }
        }
    }
}
