import SwiftUI

/// One category of the library.
struct CategoryScreen: View {
    let category: LibraryCategory

    var body: some View {
        switch category {
        case .favorites: FavoritesScreen()
        case .playlists: PlaylistsScreen()
        case .artists: ArtistsScreen()
        case .albums: AlbumsScreen()
        case .songs: SongsScreen()
        case .downloaded: DownloadedScreen()
        }
    }
}

private struct FavoritesScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    var body: some View {
        ScreenScaffold(title: localization[.favorites]) {
            LibraryList(ids: library.data.favorites, symbolName: "heart")
        }
    }
}

private struct PlaylistsScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        ScreenScaffold(title: localization[.playlists]) {
            AccentButton(title: localization[.createPlaylist], symbolName: "plus") { router.quickAdd = .create }
            if library.data.playlists.isEmpty {
                EmptyStateView(
                    symbolName: "music.note.list",
                    title: localization[.emptyList],
                    text: localization[.homePlaylistsHint]
                )
            }
            LazyVStack(spacing: 0) {
                ForEach(library.data.playlists) { list in
                    NavigationLink(value: AppRoute.playlist(list.id)) {
                        CatalogRow(
                            cover: library.cover(of: list.entries),
                            title: list.title,
                            subtitle: String(format: localization[.trackCount], list.entries.count)
                        )
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
    }
}

private struct ArtistsScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @State private var artists: [LibraryArtist]?

    var body: some View {
        ScreenScaffold(title: localization[.categoryArtists]) {
            if let artists {
                if artists.isEmpty { EmptyCategory(symbolName: "music.mic") }
                LazyVStack(spacing: 0) {
                    ForEach(artists) { artist in
                        NavigationLink(value: AppRoute.artist(ArtistLink(name: artist.name))) {
                            CatalogRow(
                                cover: library.cover(ofSongs: artist.trackIDs),
                                title: artist.name,
                                subtitle: String(format: localization[.trackCount], artist.trackIDs.count),
                                isRound: true
                            )
                        }
                        .buttonStyle(.pressable)
                    }
                }
            } else {
                LoadingRows()
            }
        }
        .task(id: library.data.items.count) {
            artists = (try? await LibraryDatabase.shared.artists()) ?? artists ?? []
        }
    }
}

private struct AlbumsScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @State private var albums: [LibraryAlbum]?

    var body: some View {
        ScreenScaffold(title: localization[.categoryAlbums]) {
            if let albums {
                if albums.isEmpty { EmptyCategory(symbolName: "square.stack") }
                LazyVGrid(columns: CardGrid.columns, spacing: Metrics.margin) {
                    ForEach(albums) { album in
                        NavigationLink(value: AppRoute.album(album)) {
                            CoverCard(
                                track: library.cover(ofSongs: album.trackIDs),
                                title: album.title,
                                subtitle: album.artist,
                                width: nil
                            )
                        }
                        .buttonStyle(.pressable)
                    }
                }
            } else {
                LoadingRows()
            }
        }
        .task(id: library.data.items.count) {
            albums = (try? await LibraryDatabase.shared.albums()) ?? albums ?? []
        }
    }
}

private struct SongsScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @State private var isDeleteDialogPresented = false
    @State private var trackToDelete: Track?

    var body: some View {
        ScreenScaffold(title: localization[.categorySongs]) {
            LibraryList(ids: library.tracks.map(\.id), symbolName: "music.note") { track in
                trackToDelete = track
                isDeleteDialogPresented = true
            }
        }
        .confirmationDialog(
            localization[.deleteQuestion],
            isPresented: $isDeleteDialogPresented,
            titleVisibility: .visible,
            presenting: trackToDelete
        ) { track in
            Button(localization[.delete], role: .destructive) {
                audio.remove(track)
                Task { await library.delete(track) }
            }
            Button(localization[.cancel], role: .cancel) {}
        } message: { track in
            Text(localization.title(of: track))
        }
    }
}

/// Files on the device and songs from the internet that are stored as a whole.
private struct DownloadedScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @State private var ids: [String]?

    var body: some View {
        ScreenScaffold(title: localization[.categoryDownloaded]) {
            if let ids {
                LibraryList(ids: ids, symbolName: "arrow.down.circle")
            } else {
                LoadingRows()
            }
        }
        .task(id: library.data.items.count) {
            let stored = (try? await AudioStreamCache.shared.storedKeys()) ?? []
            ids = library.tracks.filter { track in
                switch track.source {
                case .file: return true
                case .online(let song): return stored.contains("\(song.site.rawValue):\(song.id)")
                case .testTone: return false
                }
            }.map(\.id)
        }
    }
}

// MARK: - Album

struct AlbumScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let album: LibraryAlbum

    var body: some View {
        ScreenScaffold(title: album.title) {
            HStack(spacing: Metrics.margin) {
                CoverView(track: library.cover(ofSongs: album.trackIDs)).frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 6) {
                    Text(album.title).font(.title3.weight(.bold)).lineLimit(3)
                    if !album.artist.isEmpty {
                        NavigationLink(value: AppRoute.artist(ArtistLink(name: album.artist))) {
                            Text(album.artist).foregroundStyle(.secondary).lineLimit(1).contentShape(Rectangle())
                        }
                        .buttonStyle(.pressable)
                    }
                    Text(String(format: localization[.trackCount], album.trackIDs.count))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            LibraryList(ids: album.trackIDs, symbolName: "square.stack")
        }
    }
}

// MARK: - Parts

/// Songs of the library with a button that starts them.
struct LibraryList: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let ids: [String]
    let symbolName: String
    var playlistID: String? = nil
    var onDelete: ((Track) -> Void)? = nil

    var body: some View {
        if ids.isEmpty {
            EmptyCategory(symbolName: symbolName)
        } else {
            VStack(alignment: .leading, spacing: Metrics.margin) {
                AccentButton(title: localization[.play], symbolName: "play.fill") {
                    let queue = library.queue(ids, playlistID: playlistID)
                    if let first = queue.first { audio.play(first, in: queue) }
                }
                LibraryRows(ids: ids, playlistID: playlistID, onDelete: onDelete)
            }
        }
    }
}

private struct EmptyCategory: View {
    @EnvironmentObject private var localization: LocalizationManager

    let symbolName: String

    var body: some View {
        EmptyStateView(symbolName: symbolName, title: localization[.emptyList], text: localization[.categoryEmpty])
    }
}

/// Playlist or artist in a list.
private struct CatalogRow: View {
    let cover: Track?
    let title: String
    let subtitle: String
    var isRound = false

    var body: some View {
        HStack(spacing: Metrics.gap) {
            CoverView(track: cover, cornerRadius: isRound ? 28 : 10)
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: Metrics.gap)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}
