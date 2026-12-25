import SwiftUI

extension LibraryStore {
    func art(of list: LibraryPlaylist) -> CoverArt {
        if let picture = list.customCover.flatMap(PlaylistCoverStore.image) { return CoverArt(picture: picture) }
        return art(ofSongs: list.entries.lazy.map(\.trackID))
    }

    /// The first four different covers. With fewer of them, the first one stands alone.
    func art<IDs: Sequence>(ofSongs ids: IDs) -> CoverArt where IDs.Element == String {
        var seen: Set<String> = []
        var tracks: [Track] = []
        var plain: Track?
        for id in ids {
            guard let item = data.items[id], let track = item.playable else { continue }
            if plain == nil { plain = track }
            guard let cover = track.coverName ?? track.coverURL else { continue }
            // Every file keeps its own copy of the cover, so files of one album are told apart by their tags.
            let isFileOfAlbum = track.coverName != nil && !item.album.isEmpty
            guard seen.insert(isFileOfAlbum ? "album\n" + Credits.key(item.album) : cover).inserted else { continue }
            tracks.append(track)
            if tracks.count == CoverArt.collageCount { return CoverArt(tracks: tracks) }
        }
        return CoverArt(tracks.first ?? plain)
    }
}

/// Square cover of a list. A single song looks exactly like in `CoverView`.
struct ArtCover: View {
    let art: CoverArt
    var cornerRadius: CGFloat = Metrics.coverRadius
    var size = CoverImageCache.Size.full

    var body: some View {
        let covers = art.collage
        if art.picture == nil, covers == nil {
            CoverView(track: art.tracks.first, cornerRadius: cornerRadius, size: size)
        } else {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let picture = art.picture {
                        Image(uiImage: picture).resizable().scaledToFill()
                    } else if let covers {
                        collage(covers)
                    }
                }
                .clipShape(shape)
                .overlay {
                    if cornerRadius > 0 { shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5) }
                }
                .accessibilityHidden(true)
        }
    }

    /// - Parameter covers: Four of them, see `CoverArt.collage`.
    private func collage(_ covers: [Track]) -> some View {
        VStack(spacing: 0) {
            ForEach([0, 2], id: \.self) { row in
                HStack(spacing: 0) {
                    CoverView(track: covers[row], cornerRadius: 0, size: size)
                    CoverView(track: covers[row + 1], cornerRadius: 0, size: size)
                }
            }
        }
    }
}
