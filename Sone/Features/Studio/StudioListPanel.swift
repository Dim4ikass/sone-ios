import SwiftUI

struct StudioListPanel: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @State private var dialogs = PlaylistDialogs()
    @State private var folders = FolderDialogs()
    let list: LibraryPlaylist

    var body: some View {
        let current = library.playlist(list.id) ?? list
        StudioScroll {
            StudioActionHeader(title: current.title, subtitle: String(format: localization[.trackCount], current.entries.count)) {
                StudioPlaylistArt(list: current, radius: 4)
                    .modifier(PreviewArtwork(art: library.art(of: current), title: current.title))
            }
        } content: {
            VStack(spacing: 0) {
                StudioActionRow(symbol: "music.note.list", title: .openPlaylist) {
                    dismiss()
                    router.open(.playlist(current.id))
                }
                StudioLibraryPin(pin: Pin(current))
                StudioStartPin(target: .playlist(current.id))
                StudioActionRow(symbol: "pencil", title: .rename) { dialogs.rename(current) }
                Menu {
                    ForEach(library.data.folders.filter { $0.id != current.folderID }) { folder in
                        Button(folder.title) { move(to: folder.id) }
                    }
                    Button(localization[.newFolder]) { folders.create(with: current) }
                    if current.folderID != nil { Button(localization[.removeFromFolder]) { move(to: nil) } }
                } label: {
                    StudioActionLabel(symbol: "folder", title: localization[.moveToFolder])
                }
                .buttonStyle(.pressable)
                StudioActionRow(symbol: "trash", title: .deletePlaylist, destructive: true) { dialogs.delete(current) }
            }
        }
        .studioPanel()
        .playlistDialogs($dialogs) { dismiss() }
        .folderDialogs($folders) {}
        .onChange(of: library.playlist(list.id) == nil) { _, deleted in if deleted { dismiss() } }
    }

    private func move(to folder: String?) {
        dismiss()
        Task { await library.movePlaylist(list.id, toFolder: folder) }
    }
}

struct StudioAlbumPanel: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @State private var choosing = false
    let album: LibraryAlbum

    var body: some View {
        StudioScroll {
            StudioActionHeader(title: album.title, subtitle: album.artist) {
                ArtCover(art: CoverArt(library.picture(of: album)), cornerRadius: 4, size: .row)
                    .modifier(PreviewArtwork(art: CoverArt(library.picture(of: album)), title: album.title))
            }
        } content: {
            VStack(spacing: 0) {
                AlbumHeart(album: album)
                StudioLibraryPin(pin: Pin(album))
                if !album.trackIDs.isEmpty {
                    StudioActionRow(symbol: "text.badge.plus", title: .addToPlaylist) { choosing = true }
                }
                if let artist = Credits.primary(album.artist) {
                    StudioActionRow(symbol: "music.mic", title: .goToArtist) {
                        dismiss()
                        router.open(.artist(ArtistLink(name: artist)))
                    }
                }
            }
        }
        .studioPanel()
        .sheet(isPresented: $choosing) { StudioPlaylistPicker(ids: album.trackIDs) { dismiss() } }
    }
}
