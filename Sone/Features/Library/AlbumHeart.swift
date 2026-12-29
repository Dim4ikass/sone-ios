import SwiftUI

extension LibraryAlbum {
    var route: AppRoute {
        if let release { return .release(release, artist: artist) }
        return .album(self)
    }
}

extension LibraryStore {
    func picture(of album: LibraryAlbum) -> Track? {
        if let release = album.release { return .picture(release.cover, seed: release.title) }
        return cover(ofSongs: album.trackIDs)
    }

    func portrait(of artist: LibraryArtist) -> Track? {
        if let address = artist.cover { return .picture(address, seed: artist.name) }
        return cover(ofSongs: artist.trackIDs)
    }

    func toggleAlbum(_ album: LibraryAlbum) async -> Bool {
        guard !isBusy else { return false }
        let liked = data.likedAlbums[album.id] == nil
        isBusy = true
        defer { isBusy = false }
        do {
            let stored = try await db.setLike(album, liked: liked)
            data.likedAlbums[album.id] = stored
            return true
        } catch { return false }
    }
}

struct AlbumHeart: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var toasts: ToastCenter
    let album: LibraryAlbum

    var body: some View {
        let liked = library.data.likedAlbums[album.id] != nil
        Button {
            Task {
                if !(await library.toggleAlbum(album)) {
                    toasts.show(localization[.libraryFailure], symbolName: "exclamationmark.circle.fill")
                }
            }
        } label: {
            Image(systemName: liked ? "heart.fill" : "heart")
                .font(.title2)
                .foregroundStyle(liked ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable(haptic: true))
        .disabled(library.isBusy)
        .accessibilityLabel(localization[liked ? .unlikeAlbum : .likeAlbum])
        .accessibilityAddTraits(liked ? .isSelected : [])
    }
}
