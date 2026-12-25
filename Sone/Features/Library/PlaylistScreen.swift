import SwiftUI

struct PlaylistScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var toasts: ToastCenter
    @Environment(\.barHeight) private var barHeight
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    private enum Sheet: Identifiable {
        case add, edit, reorder, copy
        var id: Self { self }
    }

    let id: String

    @State private var text = ""
    @State private var order = ListOrder.original
    /// Nil unless songs are being chosen.
    @State private var selection: Set<String>?
    @State private var sheet: Sheet?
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
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { corner(list) }
        }
        .overlay(alignment: .bottom) {
            if let selection, let list {
                SelectionBar(
                    count: selection.count,
                    isAll: selection.count == list.entries.count,
                    onAll: { toggleAll(list) },
                    onCopy: { sheet = .copy },
                    onRemove: { remove(selection) }
                )
                .padding(.horizontal, Metrics.margin)
                .padding(.bottom, barHeight + 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.smooth, value: selection == nil)
        .playlistDialogs($dialogs) { dismiss() }
        .sheet(item: $sheet) { sheet in
            page(sheet).tint(theme.accent(for: colorScheme))
        }
    }

    @ViewBuilder
    private func content(_ list: LibraryPlaylist) -> some View {
        let shown = arranged(list)
        PlaylistHeader(list: list, songs: shown) { sheet = .add }
        if list.entries.isEmpty {
            EmptyStateView(
                symbolName: "music.note.list",
                title: localization[.emptyList],
                text: localization[.playlistEmptyHint]
            )
        } else {
            VStack(alignment: .leading, spacing: Metrics.margin) {
                ListTools(text: $text, order: $order, orders: ListOrder.allCases)
                if shown.isEmpty {
                    NothingFound()
                } else {
                    SongRows(
                        ids: shown, playlistID: id, allowsSwipes: true, selection: selection,
                        onSelect: select, onRemove: { remove([$0]) }
                    )
                }
            }
            // The last song must not end up below the bar of the selection.
            if selection != nil { Color.clear.frame(height: 72) }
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
                    Label(localization[.removeDuplicates], systemImage: "square.on.square.dashed")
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

    @ViewBuilder
    private func page(_ sheet: Sheet) -> some View {
        switch sheet {
        case .add:
            AddTracksSheet(playlistID: id)
        case .edit:
            if let list = library.playlist(id) { PlaylistEditSheet(list: list) }
        case .reorder:
            // The new order is the original one, so it has to be seen.
            ReorderSheet(playlistID: id) { order = .original }
        case .copy:
            PlaylistPickerSheet(tracks: chosenInOrder, excluded: id) { selection = nil }
        }
    }

    // MARK: - Songs

    private func arranged(_ list: LibraryPlaylist) -> [String] {
        memo(ArrangeKey(revision: library.revision, order: order, text: text)) {
            let added = Dictionary(list.entries.map { ($0.trackID, $0.addedAt) }) { first, _ in first }
            return library.arrange(list.entries.map(\.trackID), by: order, matching: text) { -(added[$0] ?? 0) }
        }
    }

    private var chosenInOrder: [String] {
        guard let selection, let list = library.playlist(id) else { return [] }
        return list.entries.map(\.trackID).filter(selection.contains)
    }

    private func select(_ track: String) {
        var chosen = selection ?? []
        if chosen.remove(track) == nil { chosen.insert(track) }
        selection = chosen
    }

    private func toggleAll(_ list: LibraryPlaylist) {
        let all = Set(list.entries.map(\.trackID))
        selection = selection == all ? [] : all
    }

    private func removeDuplicates() {
        Task {
            guard let count = await library.removeDuplicates(fromPlaylist: id) else {
                toasts.show(localization[.libraryFailure], symbolName: "exclamationmark.circle.fill")
                return
            }
            toasts.show(count == 0 ? localization[.duplicatesNone] : String(format: localization[.duplicatesRemoved], count))
        }
    }

    private func remove(_ tracks: Set<String>) {
        guard !tracks.isEmpty else { return }
        Task {
            if await library.remove(tracks, fromPlaylist: id) { selection = nil }
        }
    }
}
