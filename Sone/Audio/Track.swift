import UIKit

/// One playable item. Later steps add cases to `Source` (database, streams) and teach
/// `AudioSourceLoader` to open them. The engine and the interface stay the same.
struct Track: Identifiable, Equatable {
    enum Source: Equatable {
        case testTone
        case file(URL)
    }

    let id: String
    let source: Source
    let title: String
    let artist: String?
    let duration: TimeInterval
    let artwork: UIImage?

    /// Title and artist are localized, see `LocalizationManager.title(of:)`.
    static let testTone = Track(
        id: "sone.test-tone",
        source: .testTone,
        title: "",
        artist: nil,
        duration: ChordSynthesizer.loopDuration,
        artwork: nil
    )
}
