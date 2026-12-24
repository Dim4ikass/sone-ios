import UIKit

/// A song on one of the sites, named by the number or code that it has there.
struct OnlineReference: Equatable {
    let site: OnlineSite
    let id: String
}

/// One playable item. `AudioSourceLoader` opens its source.
struct Track: Identifiable, Equatable {
    enum Source: Equatable {
        case testTone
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

    /// What is on the device already. `RemoteCovers.load` gets the rest.
    var artwork: UIImage? {
        coverName.flatMap(CoverCache.image) ?? coverURL.flatMap(RemoteCovers.stored)
    }

    /// Title and artist are localized, see `LocalizationManager.title(of:)`.
    static let testTone = Track(
        id: "sone.test-tone",
        source: .testTone,
        title: "",
        artist: nil,
        duration: ChordSynthesizer.loopDuration,
        coverName: nil
    )
}
