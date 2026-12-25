import SwiftUI

extension LibraryStore {
    /// Kept until the library changes: a long list of songs with one cover has to be read to its end.
    func art(of list: LibraryPlaylist) -> CoverArt {
        if let known = arts[list.id] { return known }
        let art = newArt(of: list)
        arts[list.id] = art
        return art
    }

    private func newArt(of list: LibraryPlaylist) -> CoverArt {
        if let own = list.customCover, PlaylistCoverStore.has(own) { return CoverArt(own: own) }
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
        if !art.isOfUser, covers.count < CoverArt.collageCount {
            CoverView(track: covers.first, cornerRadius: cornerRadius, size: size) { failed.insert($0) }
        } else {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let picture = art.picture {
                        Image(uiImage: picture).resizable().scaledToFill()
                    } else if let own = art.own {
                        OwnCover(path: own, size: size)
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
        // A quarter is only half as wide.
        let part = size == .full ? CoverImageCache.Size.card : .row
        return VStack(spacing: 0) {
            ForEach([0, 2], id: \.self) { row in
                HStack(spacing: 0) {
                    CoverView(track: covers[row], cornerRadius: 0, size: part) { failed.insert($0) }
                    CoverView(track: covers[row + 1], cornerRadius: 0, size: part) { failed.insert($0) }
                }
            }
        }
    }
}

/// A picture that the user has chosen for a list.
private struct OwnCover: View {
    let path: String
    let size: CoverImageCache.Size

    @State private var held = HeldImage()
    @State private var arrivals = 0

    var body: some View {
        // The holder tells nobody about its changes, this number does.
        let _ = arrivals
        let picture = picture
        ZStack {
            if let picture {
                Image(uiImage: picture).resizable().scaledToFill().transition(.opacity)
            } else {
                CoverSkeleton().transition(.opacity)
            }
        }
        .animation(Motion.cover, value: picture == nil)
        .task(id: path) {
            guard ImageMemory.image(path, size) == nil else { return }
            let (path, size) = (path, size)
            let image = await Task.detached(priority: .userInitiated) { PlaylistCoverStore.image(path, size) }.value
            guard !Task.isCancelled, let image else { return }
            held.hold(image, for: path)
            arrivals += 1
        }
        .onDisappear { held.release() }
    }

    private var picture: UIImage? {
        if let cached = CoverImageCache.cached(path, size) {
            held.hold(cached, for: path)
            return cached
        }
        return held.image(for: path)
    }
}
