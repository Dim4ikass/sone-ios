import SwiftUI

struct PlaylistScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let id: String
    @State private var order = 0

    var body: some View {
        let list = library.data.playlists.first { $0.id == id }
        ScreenScaffold(title: list?.title ?? localization[.playlists]) {
            if let list {
                HStack(spacing: Metrics.margin) {
                    CoverView(track: library.cover(of: list.entries)).frame(width: 110, height: 110)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(list.title).font(.title3.weight(.bold)).lineLimit(3)
                        Text(String(format: localization[.trackCount], list.entries.count))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                if list.entries.isEmpty {
                    EmptyStateView(
                        symbolName: "music.note.list",
                        title: localization[.emptyList],
                        text: localization[.playlistEmptyHint]
                    )
                } else {
                    songs(list)
                }
            }
        }
    }

    @ViewBuilder
    private func songs(_ list: LibraryPlaylist) -> some View {
        let names: [L10nKey] = [.originalOrder, .newest, .oldest]
        LensPicker(title: localization[.sortOrder], selection: $order, items: Array(names.indices)) { localization[names[$0]] }
        LibraryList(ids: sorted(list.entries), symbolName: "music.note.list", playlistID: id)
    }

    private func sorted(_ entries: [PlaylistEntry]) -> [String] {
        if order == 0 { return entries.map(\.trackID) }
        return entries.sorted { a, b in
            if a.addedAt == b.addedAt { return a.position < b.position }
            return order == 1 ? a.addedAt > b.addedAt : a.addedAt < b.addedAt
        }.map(\.trackID)
    }
}

/// Songs with a heart. Those that exist only on the computer of a backup are shown without a function.
struct LibraryRows: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let ids: [String]
    var playlistID: String? = nil
    var onDelete: ((Track) -> Void)? = nil

    var body: some View {
        let items = ids.compactMap { library.data.items[$0] }
        let queue = library.queue(ids, playlistID: playlistID)
        let playable = Dictionary(queue.map { ($0.id, $0) }) { first, _ in first }
        let liked = Set(library.data.favorites)
        LazyVStack(spacing: 0) {
            ForEach(items) { item in
                // The number at the end of the row must not touch the heart.
                HStack(spacing: Metrics.gap) {
                    if let track = playable[item.id] {
                        TrackRow(track: track, queue: queue, onDelete: onDelete)
                    } else {
                        VStack(alignment: .leading) {
                            Text(item.title).lineLimit(1)
                            Text([item.artist, localization[.unavailable]].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
                    }
                    LikeButton(trackID: item.id, isLiked: liked.contains(item.id))
                }
            }
        }
    }
}
