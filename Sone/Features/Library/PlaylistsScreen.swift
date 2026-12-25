import SwiftUI

/// Folders first, then the playlists that lie in none of them. The search looks into the folders as well.
struct PlaylistsScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter

    @State private var text = ""
    @State private var order = ListOrder.title
    @State private var dialogs = PlaylistDialogs()
    @State private var folderDialogs = FolderDialogs()

    private var isSearching: Bool { !SongText.words(text).isEmpty }

    var body: some View {
        let folders = shownFolders
        let lists = shownPlaylists
        ScreenScaffold(title: localization[.playlists]) {
            HStack(spacing: Metrics.gap) {
                AccentButton(title: localization[.createPlaylist], symbolName: "plus") { router.quickAdd = .create }
                RoundGlassButton(symbolName: "folder.badge.plus", title: localization[.newFolder]) {
                    folderDialogs.create()
                }
            }
            if library.data.playlists.isEmpty, library.data.folders.isEmpty {
                EmptyStateView(
                    symbolName: "music.note.list",
                    title: localization[.emptyList],
                    text: localization[.homePlaylistsHint]
                )
            } else {
                ListTools(text: $text, order: $order, orders: [.title, .newest, .oldest])
                if isSearching, folders.isEmpty, lists.isEmpty { NothingFound() }
            }
            LazyVStack(spacing: 0) {
                ForEach(folders) { folder in FolderRow(folder: folder, dialogs: $folderDialogs) }
                ForEach(lists) { list in
                    PlaylistRow(list: list, dialogs: $dialogs, folderDialogs: $folderDialogs, showsFolder: isSearching)
                }
            }
            .listCard(isShown: !folders.isEmpty || !lists.isEmpty)
            .animation(Motion.smooth, value: library.data.folders)
        }
        .playlistDialogs($dialogs)
        .folderDialogs($folderDialogs)
    }

    /// Grows from new to old.
    private static func age(_ list: LibraryPlaylist) -> Int64 { -(list.entries.map(\.addedAt).max() ?? 0) }

    private var shownPlaylists: [LibraryPlaylist] {
        order.arrange(isSearching ? library.data.playlists : library.playlists(in: nil), matching: text, age: Self.age) {
            ($0.title, "")
        }
    }

    private var shownFolders: [PlaylistFolder] {
        order.arrange(library.data.folders, matching: text, age: { folder in
            library.playlists(in: folder.id).map(Self.age).min() ?? 0
        }) { ($0.title, "") }
    }
}
