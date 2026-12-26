import SwiftUI

struct FavoritesScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var sync: SyncService

    var body: some View {
        ScreenScaffold(title: localization[.favorites]) {
            SongList(ids: library.data.favorites, symbolName: "heart", allowsSwipes: true)
        }
        .onAppear { sync.pull() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    StartPinButton(.favorites)
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: 32, height: Metrics.touchTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(localization[.more])
            }
        }
    }
}

struct SongsScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @State private var fileToDelete: Track?

    var body: some View {
        ScreenScaffold(title: localization[.categorySongs], blursAtTop: true) {
            SongList(ids: library.tracks.map(\.id), symbolName: "music.note") { fileToDelete = $0 }
        }
        .fileDeletion($fileToDelete)
    }
}

/// Files of the user and songs that were downloaded. What `AudioStreamCache` keeps for a while is not shown.
struct DownloadedScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @State private var fileToDelete: Track?

    var body: some View {
        let files = library.tracks.filter { $0.site == nil }.map(\.id)
        ScreenScaffold(title: localization[.categoryDownloaded]) {
            DownloadNote()
            SongList(
                ids: library.data.downloads + files, symbolName: "arrow.down.circle",
                emptyText: .downloadedHint, allowsSwipes: true
            ) { fileToDelete = $0 }
        }
        .fileDeletion($fileToDelete)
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
                CoverView(track: library.cover(ofSongs: album.trackIDs), size: .covering(110)).frame(width: 110, height: 110)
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
            }
            SongList(ids: album.trackIDs, symbolName: "square.stack", orders: [.original, .title, .artist])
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
