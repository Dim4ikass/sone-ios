import UIKit

/// One playable item. `AudioSourceLoader` opens its source.
struct Track: Identifiable, Equatable {
    enum Source: Equatable {
        case testTone
        case file(URL)
        /// Audio from the internet, see `AudioStreamCache`. Needs a known `duration`.
        case stream(StreamLocation)
    }

    let id: String
    let source: Source
    let title: String
    let artist: String?
    let duration: TimeInterval
    let coverName: String?
    var playlistID: String? = nil

    var isStream: Bool {
        if case .stream = source { return true }
        return false
    }

    var artwork: UIImage? {
        guard let name = coverName else { return nil }
        return CoverCache.image(name)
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
