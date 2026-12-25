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
            guard let cover = track.coverKey else { continue }
            // Every file keeps its own copy of the cover, so files of one album are told apart by their tags.
            let isFileOfAlbum = track.coverName != nil && !item.album.isEmpty
            guard seen.insert(isFileOfAlbum ? "album\n" + Credits.key(item.album) : cover).inserted else { continue }
            tracks.append(track)
            if tracks.count == CoverArt.collageCount + CoverArt.spareCount { break }
        }
        return CoverArt(covers: tracks, plain: plain)
    }
}

/// Square cover of a list. A single song looks exactly like in `CoverView`. A cover that does not load gives its place to
/// the one of another song, so no quarter stays empty while the list has something to show.
struct ArtCover: View {
    let art: CoverArt
    var cornerRadius: CGFloat = Metrics.coverRadius
    var size = CoverImageCache.Size.full

    /// Addresses of covers that did not load.
    @State private var failed: Set<String> = []

    var body: some View {
        let covers = art.shown(without: failed)
        if art.picture == nil, covers.count < CoverArt.collageCount {
            CoverView(track: covers.first, cornerRadius: cornerRadius, size: size) { failed.insert($0) }
        } else {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let picture = art.picture {
                        Image(uiImage: picture).resizable().scaledToFill()
                    } else {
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

    /// - Parameter covers: Four of them, see `CoverArt.shown`.
    private func collage(_ covers: [Track]) -> some View {
        VStack(spacing: 0) {
            ForEach([0, 2], id: \.self) { row in
                HStack(spacing: 0) {
                    CoverView(track: covers[row], cornerRadius: 0, size: size) { failed.insert($0) }
                    CoverView(track: covers[row + 1], cornerRadius: 0, size: size) { failed.insert($0) }
                }
            }
        }
    }
}
