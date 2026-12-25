import UIKit

/// What stands for a list of songs: a picture of the user, four covers side by side, or one cover.
struct CoverArt {
    var picture: UIImage? = nil
    /// Four songs with different covers, or a single one.
    var tracks: [Track] = []

    static let collageCount = 4

    /// The songs of the collage, never fewer than four. Nil when one cover or the drawn one has to do.
    var collage: [Track]? {
        tracks.count >= Self.collageCount ? Array(tracks.prefix(Self.collageCount)) : nil
    }
}

extension CoverArt {
    init(_ track: Track?) { self.init(tracks: track.map { [$0] } ?? []) }

    /// Songs from the internet, for a list that is not in the library. Their covers are told apart by the address.
    init(collageOf songs: [Track]) {
        var seen: Set<String> = []
        var covers: [Track] = []
        // Not a lazy filter: a slice of it asks its condition once more for every pass. The covers that `seen` got in the
        // first pass then count as known, the second one misses the end of the slice, and Swift stops the app.
        for song in songs {
            guard let cover = song.coverKey, seen.insert(cover).inserted else { continue }
            covers.append(song)
            if covers.count == Self.collageCount { break }
        }
        if covers.count == Self.collageCount {
            self.init(tracks: covers)
        } else {
            self.init(covers.first ?? songs.first)
        }
    }
}

private extension Track {
    /// Names the cover. Nil without one, and for an address that `RemoteCovers` would not load.
    var coverKey: String? {
        if let coverName, !coverName.isEmpty { return coverName }
        return coverURL.flatMap { RemoteCovers.isAllowed($0) ? $0 : nil }
    }
}
