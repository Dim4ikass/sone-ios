import UIKit

/// What stands for a list of songs: a picture of the user, four covers side by side, or one cover.
struct CoverArt {
    /// Names it for `PlaylistCoverStore`.
    var own: String? = nil
    /// The same before it was saved.
    var picture: UIImage? = nil
    /// Four songs with different covers, or a single one.
    var tracks: [Track] = []
    /// More songs with other covers, for the ones that do not load.
    var spares: [Track] = []

    var isOfUser: Bool { own != nil || picture != nil }

    static let collageCount = 4
    static let spareCount = 8

    /// The songs of the collage, never fewer than four. Nil when one cover or the drawn one has to do.
    var collage: [Track]? {
        tracks.count >= Self.collageCount ? Array(tracks.prefix(Self.collageCount)) : nil
    }

    /// What is left without the covers that did not load: four quarters, one cover, or at worst the first song again.
    /// - Parameter failed: Addresses.
    func shown(without failed: Set<String>) -> [Track] {
        guard !failed.isEmpty else { return collage ?? Array(tracks.prefix(1)) }
        let all = tracks + spares
        let usable = all.filter { track in track.coverName != nil || track.coverURL.map { !failed.contains($0) } ?? false }
        if usable.count >= Self.collageCount { return Array(usable.prefix(Self.collageCount)) }
        return Array((usable.isEmpty ? all : usable).prefix(1))
    }
}

extension CoverArt {
    init(_ track: Track?) { self.init(tracks: track.map { [$0] } ?? []) }

    /// - Parameter covers: Songs with different covers, at most `collageCount + spareCount` of them are needed.
    init(covers: [Track], plain: Track?) {
        let count = covers.count >= Self.collageCount ? Self.collageCount : 1
        self.init(tracks: covers.isEmpty ? plain.map { [$0] } ?? [] : Array(covers.prefix(count)), spares: Array(covers.dropFirst(count)))
    }

    /// Songs from the internet, for a list that is not in the library. Their covers are told apart by the address.
    init(collageOf songs: [Track]) {
        var seen: Set<String> = []
        var covers: [Track] = []
        // Not a lazy filter: a slice of it asks its condition once more for every pass. The covers that `seen` got in the
        // first pass then count as known, the second one misses the end of the slice, and Swift stops the app.
        for song in songs {
            guard let cover = song.coverKey, seen.insert(cover).inserted else { continue }
            covers.append(song)
            if covers.count == Self.collageCount + Self.spareCount { break }
        }
        self.init(covers: covers, plain: songs.first)
    }
}

extension Track {
    /// Names the cover. Nil without one, and for an address that `RemoteCovers` would not load.
    var coverKey: String? {
        if let coverName, !coverName.isEmpty { return coverName }
        return coverURL.flatMap { RemoteCovers.isAllowed($0) ? $0 : nil }
    }
}

/// One reusable texture for the four quarters. The ordered addresses identify the pixels, not a row,
/// playlist name or transient index. Smaller variants never replace sharper cached artwork.
struct CoverComposition {
    let tracks: [Track]
    let size: CoverImageCache.Size
    let key: String

    var part: CoverImageCache.Size { size == .full ? .card : .row }

    init?(_ tracks: [Track], size: CoverImageCache.Size) {
        guard tracks.count == CoverArt.collageCount else { return nil }
        let keys = tracks.compactMap(\.coverKey)
        guard keys.count == tracks.count else { return nil }
        self.tracks = tracks
        self.size = size
        key = "collage:" + keys.map { "\($0.utf8.count):\($0)" }.joined()
    }

    var picture: UIImage? {
        for candidate in size.sharp {
            if let image = ImageMemory.image(key, candidate) { return image }
        }
        return nil
    }

    /// Arrival of the last quarter triggers a single off-main render. No work for placeholders or partial hits.
    func storeIfComplete() async {
        guard !Task.isCancelled, picture == nil, tracks.allSatisfy({ $0.hasCachedArtwork(part) }) else { return }
        _ = await RemoteCovers.local(key, size) {
            let tiles = tracks.compactMap { track -> UIImage? in
                guard track.hasCachedArtwork(part), let image = track.cachedArtwork(part)?.cgImage else { return nil }
                let side = min(image.width, image.height)
                let rect = CGRect(x: (image.width - side) / 2, y: (image.height - side) / 2, width: side, height: side)
                return image.cropping(to: rect).map { UIImage(cgImage: $0) }
            }
            guard tiles.count == CoverArt.collageCount, !Task.isCancelled else { return nil }
            let side = CGFloat(size.rawValue)
            let half = side / 2
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
            let image = renderer.image { _ in
                for (index, tile) in tiles.enumerated() {
                    tile.draw(in: CGRect(x: CGFloat(index % 2) * half, y: CGFloat(index / 2) * half, width: half, height: half))
                }
            }
            if !Task.isCancelled { ImageMemory.keep(image, key, size) }
            return image
        }
    }
}
