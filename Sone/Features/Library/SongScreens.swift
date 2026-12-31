import SwiftUI

struct FavoritesScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var sync: SyncService

    var body: some View {
        SongCollectionScreen(
            title: localization[.favorites], ids: library.data.favorites, symbolName: "heart", allowsSwipes: true,
            header: { EmptyView() },
            menuItems: { StartPinButton(.favorites) }
        )
        .onAppear { sync.pull() }
    }
}

struct SongsScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @State private var fileToDelete: Track?
    @State private var songIDs = Memo<Int, [String]>()

    var body: some View {
        let ids = songIDs(library.collectionRevision) { library.tracks.map(\.id) }
        SongCollectionScreen(
            title: localization[.categorySongs], ids: ids, symbolName: "music.note",
            onDelete: { fileToDelete = $0 },
            header: { EmptyView() },
            menuItems: { EmptyView() }
        )
        .fileDeletion($fileToDelete)
    }
}

/// Files of the user and songs that were downloaded. What `AudioStreamCache` keeps for a while is not shown.
struct DownloadedScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @State private var fileToDelete: Track?
    @State private var songIDs = Memo<Int, [String]>()

    var body: some View {
        let ids = songIDs(library.collectionRevision) {
            library.data.downloads + library.tracks.compactMap { $0.site == nil ? $0.id : nil }
        }
        SongCollectionScreen(
            title: localization[.categoryDownloaded], ids: ids,
            symbolName: "arrow.down.circle", emptyText: .downloadedHint, allowsSwipes: true,
            onDelete: { fileToDelete = $0 },
            header: { DownloadNote() },
            menuItems: { EmptyView() }
        )
        .fileDeletion($fileToDelete)
    }
}

// MARK: - Album

struct AlbumScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let album: LibraryAlbum

    var body: some View {
        SongCollectionScreen(
            title: album.title, ids: album.trackIDs, symbolName: "square.stack",
            orders: [.original, .title, .artist],
            header: { header },
            menuItems: { EmptyView() }
        )
        .recordsHomeResume(of: album)
    }

    private var header: some View {
        HStack(spacing: Metrics.margin) {
            CoverView(track: library.cover(ofSongs: album.trackIDs), size: .covering(110)).frame(width: 110, height: 110)
                .modifier(PreviewArtwork(art: CoverArt(library.cover(ofSongs: album.trackIDs)), title: album.title))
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
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            AlbumHeart(album: album)
        }
    }
}

// MARK: - Deleting files

/// Asks before a file of the user is deleted.
private struct FileDeletion: ViewModifier {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @Binding var track: Track?
    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .onChange(of: track) { _, track in if track != nil { isPresented = true } }
            .onChange(of: isPresented) { _, isPresented in if !isPresented { track = nil } }
            .confirmationDialog(
                localization[.deleteQuestion],
                isPresented: $isPresented,
                titleVisibility: .visible,
                presenting: track
            ) { track in
                Button(localization[.delete], role: .destructive) {
                    audio?.remove(track)
                    Task { await library.delete(track) }
                }
                Button(localization[.cancel], role: .cancel) {}
            } message: { track in
                Text(localization.title(of: track))
            }
    }
}

private extension View {
    func fileDeletion(_ track: Binding<Track?>) -> some View { modifier(FileDeletion(track: track)) }
}
