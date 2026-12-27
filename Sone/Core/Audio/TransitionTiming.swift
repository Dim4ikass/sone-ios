import Foundation

/// When the next track is opened and starts, and how loud both of them are meanwhile. Only numbers, no sound.
enum TransitionTiming {
    /// Length of the crossfade between two tracks. Short tracks keep at least half of their time for themselves, and a
    /// fade that starts late ends with the track. A track that repeats does not blend into itself.
    /// - Parameter left: Seconds until the end of the current track.
    static func fade(
        _ length: TimeInterval, from current: TimeInterval, to next: TimeInterval, left: TimeInterval, isSameTrack: Bool
    ) -> TimeInterval {
        isSameTrack || length <= 0 ? 0 : min(length, current / 2, next / 2, max(left, 0.05))
    }

    /// Volumes of the next and of the previous track.
    /// - Parameter progress: From 0 to 1.
    static func levels(at progress: Double, curve: CrossfadeCurve = .equalPower) -> (rise: Double, fall: Double) {
        let position = progress.clamped(to: 0...1)
        // Exact at both ends for every curve: the cosine of a right angle is not quite zero.
        if position <= 0 { return (0, 1) }
        if position >= 1 { return (1, 0) }
        switch curve {
        case .equalPower:
            let angle = position * .pi / 2
            return (sin(angle), cos(angle))
        case .linear:
            return (position, 1 - position)
        case .smooth:
            let rise = position * position * (3 - 2 * position)
            return (rise, 1 - rise)
        }
    }

    /// A download needs more time than a file that is already here.
    static func isTimeToOpen(left: TimeInterval, isOnline: Bool) -> Bool { left <= (isOnline ? 60 : 10) }

    /// Where the current track really ends. Nil as long as that is not certain enough for the transition.
    /// - Parameters:
    ///   - estimated: The length of a file, or what the server says about a stream.
    ///   - decoded: How far a stream is decoded, and whether nothing follows. Nil for a file.
    static func end(estimated: TimeInterval, decoded: (end: TimeInterval, isLast: Bool)?, fade: TimeInterval) -> TimeInterval? {
        guard let decoded else { return estimated }
        if decoded.isLast { return decoded.end }
        // Nobody hears a difference of some milliseconds in a crossfade, but in a transition without a gap.
        return fade > 0 ? estimated : nil
    }
}
