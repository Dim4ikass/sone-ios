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

    /// Name of the audio on disk, such as "youtube:abc". Percent encoding keeps every name unique and leaves no
    /// character with a meaning in a path. Nil for a file of the user.
    var storageName: String? {
        guard case .online(let song) = source else { return nil }
        return "\(song.site.rawValue):\(song.id)".addingPercentEncoding(withAllowedCharacters: .alphanumerics)
    }

    /// What is on the device already. `RemoteCovers.load` gets the rest.
    var artwork: UIImage? { artwork(.full) }

    func artwork(_ size: CoverImageCache.Size) -> UIImage? {
        coverName.flatMap { CoverCache.image($0, size) } ?? coverURL.flatMap { RemoteCovers.stored($0, size) }
    }
}
