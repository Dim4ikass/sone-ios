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
        var artwork = art(ofSongs: list.entries.lazy.map(\.trackID))
        // Never stat files inside a view update. A missing file falls back to this same list's songs.
        if let own = list.customCover, own.hasPrefix("ios:") { artwork.own = own }
        return artwork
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
    @State private var missingFile: String?
    @Environment(\.coverRefresh) private var refresh

    var body: some View {
        content.onChange(of: refresh) { _, _ in
            if !failed.isEmpty { failed.removeAll() }
            missingFile = nil
        }
    }

    @ViewBuilder private var content: some View {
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
                    } else if let own = art.own, own != missingFile {
                        OwnCover(path: own, size: size) { missingFile = own }
                    } else if let composition = CoverComposition(covers, size: size) {
                        if let picture = composition.picture {
                            Image(uiImage: picture).resizable().scaledToFill()
                        } else {
                            collage(covers, composition)
                        }
                    } else {
                        CoverView(track: covers.first, cornerRadius: 0, size: size)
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
    private func collage(_ covers: [Track], _ composition: CoverComposition) -> some View {
        return VStack(spacing: 0) {
            ForEach([0, 2], id: \.self) { row in
                HStack(spacing: 0) {
                    CoverView(track: covers[row], cornerRadius: 0, size: composition.part, composition: composition) { failed.insert($0) }
                    CoverView(track: covers[row + 1], cornerRadius: 0, size: composition.part, composition: composition) { failed.insert($0) }
                }
            }
        }
    }
}

/// A picture that the user has chosen for a list.
private struct OwnCover: View {
    let path: String
    let size: CoverImageCache.Size
    let unavailable: () -> Void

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
        .task(id: "\(size.rawValue) \(path)") {
            let (path, size) = (path, size)
            let image = await RemoteCovers.local(path, size) { PlaylistCoverStore.image(path, size) }
            guard !Task.isCancelled else { return }
            guard let image else { unavailable(); return }
            guard held.image(for: path) !== image else { return }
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
