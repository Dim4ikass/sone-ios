import SwiftUI

/// All playlists. A swipe to the left deletes one, a long press shows what else can be done.
struct PlaylistsScreen: View {
    @EnvironmentObject private var downloads: OfflineDownloadManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter

    @State private var text = ""
    @State private var order = ListOrder.title
    @State private var dialogs = PlaylistDialogs()

    var body: some View {
        let playlists = library.data.playlists
        let shown = order.arrange(playlists, matching: text, age: { -($0.entries.map(\.addedAt).max() ?? 0) }) {
            ($0.title, "")
        }
        ScreenScaffold(title: localization[.playlists]) {
            AccentButton(title: localization[.createPlaylist], symbolName: "plus") { router.quickAdd = .create }
            if playlists.isEmpty {
                EmptyStateView(
                    symbolName: "music.note.list",
                    title: localization[.emptyList],
                    text: localization[.homePlaylistsHint]
                )
            } else {
                ListTools(text: $text, order: $order, orders: [.title, .newest, .oldest])
                if shown.isEmpty { NothingFound() }
            }
            LazyVStack(spacing: 0) {
                ForEach(shown) { list in row(list) }
            }
        }
        .playlistDialogs($dialogs)
    }

    private func row(_ list: LibraryPlaylist) -> some View {
        NavigationLink(value: AppRoute.playlist(list.id)) {
            CatalogRow(
                cover: library.cover(of: list.entries),
                title: list.title,
                subtitle: String(format: localization[.trackCount], list.entries.count)
            )
        }
        .buttonStyle(.pressable)
        .contextMenu {
            Button { dialogs.rename(list) } label: { Label(localization[.rename], systemImage: "pencil") }
            Button { downloads.download(missing(list)) } label: {
                Label(localization[.downloadPlaylist], systemImage: "arrow.down.circle")
            }
            Button(role: .destructive) { dialogs.delete(list) } label: {
                Label(localization[.deletePlaylist], systemImage: "trash")
            }
        }
        .rowSwipe(left: RowAction(title: localization[.delete], symbolName: "trash", color: .red, isDestructive: true) {
            dialogs.delete(list)
        })
    }

    /// Songs that are not on the device yet.
    private func missing(_ list: LibraryPlaylist) -> [Track] {
        let stored = Set(library.data.downloads)
        return library.queue(list.entries.map(\.trackID)).filter { $0.site != nil && !stored.contains($0.id) }
    }
}
