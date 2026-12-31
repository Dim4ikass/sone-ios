import Foundation

/// Decides which song the cache for Wi-Fi loads next.
struct AutoCachePlan {
    enum Step: Equatable {
        case load(Track)
        case waitForWiFi
        /// No missing song fits into the cache.
        case full
        /// Everything is there.
        case done
    }

    /// The rest stays free for what is played, otherwise every new song would push out another one.
    private static let share = 0.9
    /// About 160 kbit/s, a little more than the best audio of YouTube.
    private static let bytesPerSecond = 20_000.0

    var limit: Int64
    var used: Int64
    var isOnWiFi: Bool

    /// Known before the download only as an estimate.
    static func size(of track: Track) -> Int64 {
        let bytes = (track.duration > 0 ? track.duration : 300) * bytesPerSecond
        return Int64(exactly: bytes.rounded(.towardZero)) ?? .max
    }

    /// - Parameters:
    ///   - songs: The most important first.
    ///   - stored: Keys of the songs that are on the device or cannot be loaded, see `Track.storedKey`.
    func next(of songs: [Track], without stored: Set<String>) -> Step {
        let missing = songs.filter { song in song.storedKey.map { !stored.contains($0) } ?? false }
        guard !missing.isEmpty else { return .done }
        guard isOnWiFi else { return .waitForWiFi }
        let room = Int64(Double(limit) * Self.share) - used
        return missing.first { Self.size(of: $0) <= room }.map(Step.load) ?? .full
    }
}
