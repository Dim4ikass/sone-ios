import Foundation

/// Tells a single tap on "next" from a quick series of them. The first tap counts at once. Every further one that comes
/// within the window only turns the page, and the song on which the series ends is opened once.
struct SkipCoalescer {
    enum Step: Equatable {
        /// Open the song now.
        case now
        /// Show the song. Open it when nothing has followed for `window`.
        case later
    }

    /// Longest pause between two taps of a series, in seconds. The end of a series is recognized after the same time:
    /// with a shorter wait a slow series would open songs in the middle of it.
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

extension AudioEngineManager {
    /// A series of taps is still running: the queue is ahead of the music.
    var isSkipping: Bool { skipTask != nil }

    /// Goes to a place of the playing order for a tap on "next" or "previous", or a swipe that means the same.
    func skip(to place: Int, isBack: Bool = false) {
        limits.didPlay()
        queue.move(to: place, isBack: isBack)
        guard let track = queue.current else { return }
        switch skips.tap(at: ProcessInfo.processInfo.systemUptime) {
        case .now: load(track)
        case .later: turn(to: track)
        }
    }

    /// Shows a track that is probably not the last one of the series. Nothing here waits, reads or writes.
    private func turn(to track: Track) {
        skipTask?.cancel()
        skipTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(SkipCoalescer.window))
            guard !Task.isCancelled, let self else { return }
            skipTask = nil
            // Pause may have been pressed in the meantime.
            load(track, at: basePosition, starts: startsWhenReady)
        }
        loadTask?.cancel()
        waitsForSimilar = false
        if voice != nil {
            // The first song of the series was fast enough to sound for a moment. That is not a play for the history.
            audibleSince = nil
            haltVoices()
            disarm()
        }
        listening = nil
        if loaded != nil { loaded = nil }
        sourceInfo = SourceInfo(expecting: track)
        currentTrack = track
        basePosition = 0
        if !startsWhenReady { startsWhenReady = true }
        if state != .preparing { state = .preparing }
    }

    /// Returns when the series is over. For everything that asks the disk or the internet about the current track.
    func waitForSkips() async {
        while let task = skipTask, !Task.isCancelled { await task.value }
    }
}
