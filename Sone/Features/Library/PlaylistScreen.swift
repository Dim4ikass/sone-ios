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
    @State private var memo = Memo<ArrangeKey, [String]>()

    init(id: String) {
        self.id = id
    }

    var body: some View {
        let list = library.playlist(id)
        ScreenScaffold(title: list?.title ?? localization[.playlists]) {
            if let list { content(list) }
        }
        .modifier(SongIndex(order: order, ids: order == .title || order == .artist ? list.map(arranged) ?? [] : []))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { corner(list) }
        }
        .environment(\.barHeight, barHeight + (selection == nil ? 0 : 72))
        .overlay(alignment: .bottom) {
            if let selection, let list { bar(selection, of: list) }
        }
        .animation(Motion.smooth, value: selection == nil)
        // A sync can take songs away while they are chosen.
        .onChange(of: library.revision) { _, _ in
            guard selection != nil, let list = library.playlist(id) else { return }
            if list.entries.isEmpty {
                selection = nil
            } else {
                selection?.formIntersection(list.entries.map(\.trackID))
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
    private func content(_ list: LibraryPlaylist) -> some View {
        let shown = arranged(list)
        PlaylistHeader(list: list, songs: shown) { sheet = .add }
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
                if shown.isEmpty {
                    NothingFound()
                } else {
                    SongRows(
                        ids: shown, playlistID: id, allowsSwipes: true, selection: selection,
                        onSelect: select, onRemove: { remove([$0]) }
                    )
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
        let shown = arranged(list)
        return SongSelectionBar(
            count: selection.count,
            isAll: SongChoice.isAll(selection, shown: shown),
            isFiltered: shown.count < list.entries.count,
            canChooseAll: !shown.isEmpty,
            hiddenCount: SongChoice.hidden(selection, shown: shown),
            canPlay: selection.contains { library.data.items[$0]?.playable != nil },
            addTitle: .addToOtherPlaylist,
            onAll: { self.selection = SongChoice.toggledAll(selection, shown: shown) },
            onPlay: { playChosen(list) },
            onAdd: { sheet = .copy(chosen(of: list)) },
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

    private func arranged(_ list: LibraryPlaylist) -> [String] {
        memo(ArrangeKey(revision: library.revision, order: order, text: text)) {
            sorted(list.entries.map(\.trackID), of: list, matching: text)
        }
    }

    private func sorted(_ tracks: [String], of list: LibraryPlaylist, matching text: String) -> [String] {
        let added = Dictionary(list.entries.map { ($0.trackID, $0.addedAt) }) { first, _ in first }
        return library.arrange(tracks, by: order, matching: text) { -(added[$0] ?? 0) }
    }

    /// In the order of the screen, also those that the search hides at the moment.
    private func chosen(of list: LibraryPlaylist) -> [String] {
        guard let selection else { return [] }
        return sorted(list.entries.map(\.trackID).filter(selection.contains), of: list, matching: "")
    }

    private func playChosen(_ list: LibraryPlaylist) {
        let queue = library.queue(chosen(of: list), playlistID: id)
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
