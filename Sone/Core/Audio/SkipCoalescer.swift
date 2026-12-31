import Foundation

/// Coalesce secondary work (lyrics, artist details and checkpoints) while skipping.
/// Audio starts loading on every tap and superseded loads are cancelled.
struct SkipCoalescer {
    enum Step: Equatable {
        /// Fetch details now.
        case now
        /// Fetch details after the last tap.
        case later
    }

    /// Longest pause between two taps of a series, in seconds.
    static let window: TimeInterval = 0.24

    private var last: TimeInterval?

    init() {}

    /// - Parameter time: Seconds of a clock that never goes back.
    mutating func tap(at time: TimeInterval) -> Step {
        defer { last = time }
        guard let last, time - last < Self.window else { return .now }
        return .later
    }
}

extension PlaybackQueue {
    /// The same ID may occur several times or point to a replaced file.
    func canUsePrepared(_ prepared: Track, at place: Int) -> Bool {
        guard place != index, place == following, place == skipTarget else { return false }
        return prepared.hasSameAudio(as: self[place])
    }
}

extension AudioEngineManager {
    /// Goes to a place of the playing order for a tap on "next" or "previous", or a swipe that means the same.
    func skip(to place: Int, isBack: Bool = false) {
        guard queue.positions.indices.contains(place) else { return }
        limits.didPlay()
        // A pending full-file prefetch must never block the streaming path.
        var prepared: LoadedTrack?
        if case .ready(let item)? = next, queue.canUsePrepared(item.track, at: place) {
            prepared = item
        }
        queue.move(to: place, isBack: isBack)
        guard let track = queue.current else { return }
        let deferDetails = skips.tap(at: ProcessInfo.processInfo.systemUptime) == .later
        // A fleeting sample during a burst is not a play for the listening history.
        if deferDetails { audibleSince = nil }
        load(track, prepared: prepared)
        guard deferDetails else { return }
        skipTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(SkipCoalescer.window))
            guard !Task.isCancelled else { return }
            self?.skipTask = nil
        }
    }

    /// Wait only for secondary work. The task never controls playback, pause or seek.
    func waitForSkips() async {
        while let task = skipTask, !Task.isCancelled { await task.value }
    }
}
