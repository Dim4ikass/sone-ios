import AVFoundation
import Combine

/// Plays the queue through `AudioGraph` and keeps the lock screen in sync.
///
/// The next track is opened a few seconds before the current one ends. Without a crossfade it is
/// lined up behind the current track, with one it starts on the second deck while the first fades out.
///
/// The parts are in `AudioEngineManager+….swift`. They share the members below, so these cannot be private.
/// Everything outside of the engine only reads them and calls the functions for transport, queue and sound.
@MainActor
final class AudioEngineManager: ObservableObject {
    @Published var state: PlaybackState = .idle
    @Published var currentTrack: Track?
    @Published var queue = PlaybackQueue()
    /// Active track or artist radio stream, nil for normal playback.
    @Published var radioSource: RadioSource?
    /// Together with `state` and `outputInfo` everything about the engine. Never missing, only incomplete.
    @Published var sourceInfo = SourceInfo()
    @Published var outputInfo = OutputInfo()
    /// Grows with every jump, so that a paused progress bar redraws.
    @Published private(set) var seekCount = 0
    /// False when playback was paused or interrupted while a track was loading.
    @Published var startsWhenReady = false
    /// Loading can finish and enter .paused before the system returns the session.
    var preparationInterrupted = false
    @Published var speed = PlaybackSpeed()
    /// Set by the sleep timer. The queue does not go on by itself then.
    var stopsAfterTrack = false {
        didSet {
            guard stopsAfterTrack, !oldValue else { return }
            stopPrefetch()
            disarm()
            let alreadyEnded = waitsForSimilar
            stopAutoplay()
            if alreadyEnded { endQueue() }
        }
    }

    /// Similar tracks follow when the queue ends.
    var autoplays = false
    /// Looks for them. Gets the last track of the queue and everything that is in it.
    var findSimilar: ((Track, [Track]) async -> [Track])?
    /// Loads more tracks when approaching the end of an active radio queue.
    var findRadioMore: ((RadioSource, Track, [Track]) async -> [Track])?
    /// Looks for another upload of a track that is gone, see `recover`. True when a second attempt makes sense.
    var repair: ((Track, Error) async -> Bool)?
    /// Receives a track that could not be played while the queue goes on.
    var onSkipBroken: ((Track) -> Void)?
    var limits = RepairLimits()
    /// Called right before music starts, so that nothing else sounds at the same time.
    var onWillPlay: (() -> Void)?

    /// The radio plays through the same audio session.
    var onSessionEvent: ((AudioSessionController.Event) -> Void)?

    /// Supplies localized texts and artwork for the lock screen.
    var presentation: ((Track) -> TrackPresentation)?
    /// Receives the same session again with more seconds while the track plays on.
    var onListen: ((ListeningSession) -> Void)?
    /// Called every few seconds while music plays, so that the position can be remembered.
    var onProgress: (() -> Void)?
    /// The music has ended because of `stopsAfterTrack`.
    var onStopAfterTrack: (() -> Void)?

    enum NextTrack {
        case loading
        case ready(LoadedTrack)
        case failed
    }

    /// The next track is on a deck and starts by itself when the current one reaches `time`.
    struct Transition {
        let voice: Voice
        var place: Int
        let time: TimeInterval
        let fade: TimeInterval
        /// The deck is loaded, but nobody has started it yet.
        let startsByHand: Bool
    }

    static let frame = 1.0 / 60
    static let idleDelay = 0.5
    /// Time constant of a change in loudness. After three of them it is complete.
    static let glide = 0.3

    let session = AudioSessionController()
    let nowPlaying = NowPlayingController()
    let playingArtwork = HeldImage()
    // Neither a restored queue nor late artwork represents a new playback session.
    var stoppedBySystem = false
    let graph = AudioGraph()
    var enhancements = PlaybackEnhancements()

    var loaded: LoadedTrack? {
        didSet { primedPosition = nil }
    }
    /// The current track while playing or paused with its buffers retained.
    var voice: Voice?
    /// Position of the current track while it does not sound.
    var basePosition: TimeInterval = 0
    /// Position for which a stream has its first buffers ready.
    var primedPosition: TimeInterval?

    var next: NextTrack?
    /// The track that is loaded to the disk long before its turn, see `cacheNext`.
    var ahead: (track: Track, task: Task<Void, Never>)?
    var transition: Transition?
    /// The previous track during a crossfade.
    var outgoing: (voice: Voice, fade: TimeInterval, curve: CrossfadeCurve)?

    var listening: ListeningSession?
    var audibleSince: TimeInterval?
    var lastTick: TimeInterval = 0
    var lastProgress: TimeInterval = 0

    /// The track that the search for similar ones has started from.
    var autoplaySeed: Track.ID?
    /// The queue is over, and the search is still running.
    var waitsForSimilar = false

    var autoplayTask: Task<Void, Never>?
    var loadTask: Task<Void, Never>?
    var networkAttempt = 0
    var networkResumeAt: TimeInterval = 0
    /// See `SkipCoalescer`.
    var skips = SkipCoalescer()
    var skipTask: Task<Void, Never>?
    var nextTask: Task<Void, Never>?
    var measureTask: Task<Void, Never>?
    var shuffleTask: Task<Void, Never>?
    var monitor: Task<Void, Never>?

    init() {
        outputInfo = session.outputInfo
        session.onEvent = { [weak self] event in
            self?.handle(event)
            self?.onSessionEvent?(event)
        }
        nowPlaying.onCommand = { [weak self] command in self?.handle(command) }
    }

    // MARK: - State for the interface

    var isPlaying: Bool { state == .playing }

    /// Play or about to play. Drives the play/pause button, so it reacts at once while a file loads.
    var isActive: Bool { state == .playing || (state == .preparing && startsWhenReady) }

    var duration: TimeInterval { loaded?.source.duration ?? currentTrack?.duration ?? 0 }

    var currentTime: TimeInterval {
        guard let voice else { return basePosition }
        guard duration > 0 else { return voice.position }
        return min(voice.position, duration)
    }

    var canSkipForward: Bool { queue.skipTarget != nil }

    var canSkipToPrevious: Bool { queue.index > 0 }

    // MARK: - Transport

    func play(_ track: Track, in tracks: [Track], isMix: Bool = false) {
        stopAutoplay()
        radioSource = nil
        if let position = tracks.firstIndex(where: { $0.id == track.id }) {
            queue.start(tracks, at: position, isMix: isMix)
        } else {
            queue.start([track], at: 0)
        }
        limits.didPlay()
        load(track)
        requestSmartOrder()
    }

    /// Shows the queue of the last launch, paused. Its audio is opened when somebody presses play.
    func restore(_ queue: PlaybackQueue, at position: TimeInterval) {
        guard currentTrack == nil, state == .idle, let track = queue.current else { return }
        radioSource = nil
        self.queue = queue
        stoppedBySystem = true
        basePosition = track.duration > 0 ? min(max(0, position), track.duration) : max(0, position)
        sourceInfo = SourceInfo(expecting: track)
        currentTrack = track
        state = .paused
        updateNowPlaying()
    }

    func togglePlayPause() {
        if isActive { pause() } else { resume() }
    }

    func resume() {
        preparationInterrupted = false
        stoppedBySystem = false
        switch state {
        case .playing:
            return
        case .preparing:
            startsWhenReady = true
        case .idle, .paused, .interrupted, .failed:
            if loaded != nil {
                start()
            } else if let track = currentTrack {
                load(track, at: basePosition)
            }
        }
    }

    func pause() {
        preparationInterrupted = false
        switch state {
        case .playing:
            suspend(as: .paused)
            graph.pause()
        case .preparing:
            startsWhenReady = false
        case .interrupted:
            state = .paused
            updateNowPlaying()
        case .idle, .paused, .failed:
            return
        }
    }

    func seek(to time: TimeInterval) {
        // Loading and restored tracks can have a seek target before they have a source.
        guard currentTrack != nil, !waitsForSimilar,
              let target = state.seekTarget(time, duration: duration, hasSource: loaded != nil) else { return }
        if state == .paused, voice != nil { haltVoices() }
        basePosition = target
        seekCount += 1
        if isActive && loaded != nil {
            start()
        } else {
            updateNowPlaying()
        }
    }

    func skipForward() {
        guard let place = queue.skipTarget else { return }
        skip(to: place)
    }

    /// Goes to the previous track, or back to the start if the track has been playing for a while.
    func skipBack() {
        if !canSkipToPrevious || currentTime > 3 {
            seek(to: 0)
        } else {
            skipToPrevious()
        }
    }

    /// Always changes the track, unlike `skipBack`.
    func skipToPrevious() {
        guard canSkipToPrevious else { return }
        skip(to: queue.index - 1, isBack: true)
    }

    /// Call after a file was deleted.
    func remove(_ track: Track) {
        if currentTrack?.id == track.id {
            stop()
        } else {
            queue.remove(track.id)
            followingChanged()
        }
    }
}
