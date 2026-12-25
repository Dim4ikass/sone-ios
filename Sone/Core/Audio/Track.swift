import UIKit

/// A song on one of the sites, named by the number or code that it has there.
struct OnlineReference: Equatable {
    let site: OnlineSite
    let id: String
}

/// One playable item. `AudioSourceLoader` opens its source.
struct Track: Identifiable, Equatable {
    enum Source: Equatable {
        case file(URL)
        /// Audio from the internet, see `AudioStreamCache`.
        case online(OnlineReference)
    }

    let id: String
    let source: Source
    let title: String
    let artist: String?
    /// 0 when a site does not tell the length.
    let duration: TimeInterval
    let coverName: String?
    var coverURL: String? = nil
    var playlistID: String? = nil

    var site: OnlineSite? {
        if case .online(let song) = source { return song.site }
        return nil
    }

    /// Names the song in the caches and in the log, such as "youtube:abc". Nil for a file of the user.
    var storedKey: String? {
        guard case .online(let song) = source else { return nil }
        return "\(song.site.rawValue):\(song.id)"
    }

    /// `storedKey` as a file name. Percent encoding keeps every name unique and leaves no character with a meaning in a
    /// path.
    var storageName: String? { storedKey?.addingPercentEncoding(withAllowedCharacters: .alphanumerics) }

    /// What is on the device already. `RemoteCovers.load` gets the rest.
    var artwork: UIImage? { artwork(.full) }

    func artwork(_ size: CoverImageCache.Size) -> UIImage? {
        coverName.flatMap { CoverCache.image($0, size) } ?? coverURL.flatMap { RemoteCovers.stored($0, size) }
    }

    /// From memory alone, in any size: a picture that is there at once beats a sharper one that has to be read.
    func cachedArtwork(_ size: CoverImageCache.Size) -> UIImage? {
        for size in size == .full ? [.full, .row] : [CoverImageCache.Size.row, .full] {
            if let hit = coverName.flatMap({ CoverCache.cached($0, size) }) { return hit }
            if let hit = coverURL.flatMap({ CoverImageCache.cached($0, size) }) { return hit }
        }
        return nil
    }

    /// Not on the main actor: reads the disk and asks the network if it has to.
    func loadArtwork(_ size: CoverImageCache.Size) async -> UIImage? {
        if let artwork = artwork(size) { return artwork }
        guard let coverURL else { return nil }
        return await RemoteCovers.load(coverURL, size)
    }
}
