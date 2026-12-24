import SwiftUI

struct PlaylistScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    let id: String
    @State private var order = 0

    var body: some View {
        let list = library.data.playlists.first { $0.id == id }
        ScreenScaffold(title: list?.title ?? localization[.playlists]) {
            Picker(localization[.sortOrder], selection: $order) {
                Text(localization[.originalOrder]).tag(0)
                Text(localization[.newest]).tag(1)
                Text(localization[.oldest]).tag(2)
            }
            .pickerStyle(.segmented)
            LibraryRows(ids: sorted(list?.entries ?? []), playlistID: id)
        }
    }

    private func sorted(_ entries: [PlaylistEntry]) -> [String] {
        if order == 0 { return entries.map(\.trackID) }
        return entries.sorted { a, b in
            if a.addedAt == b.addedAt { return a.position < b.position }
            return order == 1 ? a.addedAt > b.addedAt : a.addedAt < b.addedAt
        }.map(\.trackID)
    }
}

struct LibraryRows: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    let ids: [String]
    var playlistID: String? = nil
    var onDelete: ((Track) -> Void)? = nil

    private func contextual(_ original: Track) -> Track {
        var track = original
        track.playlistID = playlistID
        return track
    }

    var body: some View {
        let items = ids.compactMap { library.data.items[$0] }
        let queue = items.compactMap(\.playable).map { contextual($0) }
        let liked = Set(library.data.favorites)
        LazyVStack(spacing: 0) {
            if items.isEmpty { Text(localization[.emptyList]).foregroundStyle(.secondary) }
            ForEach(items) { item in
                HStack {
                    if let track = item.playable {
                        TrackRow(track: contextual(track), queue: queue)
                            .contextMenu {
                                if let action = onDelete {
                                    Button(role: .destructive) { action(track) } label: {
                                        Label(localization[.delete], systemImage: "trash")
                                    }
                                    .disabled(library.isBusy)
                                }
                            }
                    } else {
                        VStack(alignment: .leading) {
                            Text(item.title).lineLimit(1)
                            Text([item.artist, localization[.unavailable]].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
                    }
                    Button {
                        Task { await library.toggle(item.id) }
                    } label: {
                        Image(systemName: liked.contains(item.id) ? "heart.fill" : "heart")
                            .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                    }
                    .buttonStyle(.pressable)
                    .disabled(library.isBusy)
                    .accessibilityLabel(localization[liked.contains(item.id) ? .unlike : .like])
                }
            }
        }
    }
}
