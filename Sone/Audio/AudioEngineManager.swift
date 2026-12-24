import AVFoundation
import Combine

/// Plays the queue through `AudioGraph` and keeps the lock screen in sync.
///
/// The next track is opened a few seconds before the current one ends. Without a crossfade it is
/// lined up behind the current track, with one it starts on the second deck while the first fades out.
@MainActor
final class AudioEngineManager: ObservableObject {
    @Published private(set) var state: PlaybackState = .idle
    @Published private(set) var currentTrack: Track?
    @Published private(set) var queue = PlaybackQueue()
    /// Together with `state` and `outputInfo` everything about the engine. Never missing, only incomplete.
    @Published private(set) var sourceInfo = SourceInfo()
    @Published private(set) var outputInfo = OutputInfo()
    /// Grows with every jump, so that a paused progress bar redraws.
    @Published private(set) var seekCount = 0
    /// False when the user pressed pause while the track was still loading.
    @Published private var startsWhenReady = false

    /// Supplies localized texts and artwork for the lock screen.
    var presentation: ((Track) -> TrackPresentation)?
    /// Receives the same session again with more seconds while the track plays on.
    var onListen: ((ListeningSession) -> Void)?

    private enum NextTrack {
        case loading
        case ready(LoadedTrack)
        case failed
    }

    /// The next track is on a deck and starts by itself when the current one reaches `time`.
    private struct Transition {
        let voice: Voice
        let place: Int
        let time: TimeInterval
        let fade: TimeInterval
    }

    private static let frame = 1.0 / 60
    private static let idleDelay = 0.5

    private let session = AudioSessionController()
    private let nowPlaying = NowPlayingController()
    private let graph = AudioGraph()
    private var enhancements = PlaybackEnhancements()

    private var loaded: LoadedTrack? {
        didSet { primedPosition = nil }
    }
    /// The current track while it sounds.
    private var voice: Voice?
    /// Position of the current track while it does not sound.
    private var basePosition: TimeInterval = 0
    /// Position for which a stream has its first buffers ready.
    private var primedPosition: TimeInterval?

    private var next: NextTrack?
    private var transition: Transition?
    /// The previous track during a crossfade.
    private var outgoing: (voice: Voice, fade: TimeInterval)?

    private var listening: ListeningSession?
    private var audibleSince: TimeInterval?
    private var lastTick: TimeInterval = 0
    private var loopCount = 0

    private var loadTask: Task<Void, Never>?
    private var nextTask: Task<Void, Never>?
    private var measureTask: Task<Void, Never>?
    private var shuffleTask: Task<Void, Never>?
    private var monitor: Task<Void, Never>?

    init() {
        outputInfo = session.outputInfo
        session.onEvent = { [weak self] event in self?.handle(event) }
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
        if voice.item.source.isLoop {
            return voice.position.truncatingRemainder(dividingBy: duration)
        }
        return min(voice.position, duration)
    }

    var canSkipForward: Bool { queue.skipTarget != nil }

    var canSkipToPrevious: Bool { queue.index > 0 }

    // MARK: - Transport

    func play(_ track: Track, in tracks: [Track]) {
        if let position = tracks.firstIndex(where: { $0.id == track.id }) {
            queue.start(tracks, at: position)
        } else {
            queue.start([track], at: 0)
        }
        load(track)
        requestSmartOrder()
    }

    func togglePlayPause() {
        if isActive { pause() } else { resume() }
    }

    func resume() {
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

    func stop() {
        loadTask?.cancel()
        shuffleTask?.cancel()
        endListening()
        haltVoices()
        disarm()
        graph.pause()
        loaded = nil
        sourceInfo = SourceInfo()
        currentTrack = nil
        queue.clear()
        basePosition = 0
        state = .idle
        nowPlaying.clear()
    }

    func seek(to time: TimeInterval) {
        guard loaded != nil else { return }
        basePosition = min(max(0, time), duration)
        seekCount += 1
        if isActive {
            start()
        } else {
            updateNowPlaying()
        }
    }

    func skipForward() {
        guard let place = queue.skipTarget else { return }
        queue.move(to: place)
        loadCurrent()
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
        queue.move(to: queue.index - 1)
        loadCurrent()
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

    // MARK: - Queue

    /// Plays the track at a place of the playing order.
    func jump(to place: Int) {
        guard queue.playingOrder.indices.contains(place), place != queue.index else { return }
        queue.move(to: place)
        loadCurrent()
    }

    func setShuffle(_ mode: ShuffleMode) {
        guard mode != queue.shuffle else { return }
        queue.setShuffle(mode)
        requestSmartOrder()
        followingChanged()
    }

    func setRepeat(_ mode: RepeatMode) {
        guard mode != queue.repeatMode else { return }
        queue.repeatMode = mode
        followingChanged()
    }

    /// The queue already has a random order. It stays if the play history cannot be read.
    private func requestSmartOrder() {
        shuffleTask?.cancel()
        guard queue.shuffle == .smart, queue.list.count > 2 else { return }
        let tracks = queue.list
        let first = queue.currentPosition
        let revision = queue.revision
        shuffleTask = Task { [weak self] in
            let order = try? await SmartShuffle.order(of: tracks, first: first)
            guard let order, !Task.isCancelled else { return }
            self?.applySmartOrder(order, revision: revision)
        }
    }

    private func applySmartOrder(_ order: [Int], revision: Int) {
        guard revision == queue.revision else {
            // The next track has started in the meantime.
            requestSmartOrder()
            return
        }
        queue.apply(order)
        followingChanged()
    }

    private func followingChanged() {
        disarm()
        updateNowPlaying()
    }

    // MARK: - Sound

    func apply(_ equalizer: EqualizerSettings, _ enhancements: PlaybackEnhancements) {
        graph.apply(equalizer.active)
        guard enhancements != self.enhancements else { return }
        self.enhancements = enhancements
        disarm()
        measureGain()
    }

    /// The factor that brings a track to the common level.
    private func level(of item: LoadedTrack) -> Double {
        enhancements.normalization ? pow(10, (item.gain ?? 0) / 20) : 1
    }

    /// The track plays at its own level until the result is there, then it glides to the common one.
    private func measureGain() {
        guard enhancements.normalization, let item = loaded, item.gain == nil, let url = item.source.fileURL
        else { return }
        measureTask?.cancel()
        measureTask = Task {
            let gain = await LoudnessMeter.gain(of: item.track, at: url)
            guard !Task.isCancelled else { return }
            item.gain = gain
        }
    }

    // MARK: - Lock screen

    /// Call after a language change.
    func updateNowPlaying() {
        guard let track = currentTrack, let presentation = presentation?(track) else { return }
        nowPlaying.update(
            NowPlayingController.Item(
                id: track.id,
                presentation: presentation,
                duration: duration,
                elapsed: currentTime,
                isPlaying: state == .playing,
                canSkipForward: canSkipForward,
                shuffle: queue.shuffle,
                repeatMode: queue.repeatMode
            )
        )
    }

    // MARK: - Loading

    private func loadCurrent() {
        guard let track = queue.current else { return }
        load(track)
    }

    private func load(_ track: Track, at position: TimeInterval = 0, starts: Bool = true) {
        loadTask?.cancel()
        endListening()
        haltVoices()
        disarm()
        loaded = nil
        sourceInfo = SourceInfo(expecting: track)
        currentTrack = track
        basePosition = position
        startsWhenReady = starts
        state = .preparing
        updateNowPlaying()

        let isMeasured = enhancements.normalization
        loadTask = Task { [weak self] in
            await AudioStreamCache.shared.keep([track])
            // A known gain applies from the first sample. Without normalization nothing waits for the
            // database, which may be busy with a scan.
            var gain: Double?
            if isMeasured { gain = await LoudnessMeter.storedGain(of: track) }
            let result = await Result { try await AudioSourceLoader.load(track) }
            guard !Task.isCancelled else { return }
            switch result {
            case .success(let source): self?.finishLoading(LoadedTrack(track: track, source: source, gain: gain))
            case .failure(let error): self?.fail(PlaybackError(error))
            }
        }
    }

    private func finishLoading(_ item: LoadedTrack) {
        loaded = item
        sourceInfo = item.source.info
        measureGain()
        if startsWhenReady {
            start()
        } else {
            state = .paused
            updateNowPlaying()
        }
    }

    /// Fills the first buffers of a stream, which takes as long as the network needs.
    private func prime(_ decoder: StreamDecoder) {
        let position = basePosition
        loadTask?.cancel()
        startsWhenReady = true
        state = .preparing
        updateNowPlaying()
        loadTask = Task { [weak self] in
            let isReady = (try? await decoder.prime(at: position)) != nil
            guard !Task.isCancelled else { return }
            self?.finishPriming(at: position, isReady: isReady)
        }
    }

    private func finishPriming(at position: TimeInterval, isReady: Bool) {
        guard isReady else {
            // The next attempt has to open the stream again.
            loaded = nil
            fail(.unreadableSource)
            return
        }
        primedPosition = position
        if startsWhenReady {
            start()
        } else {
            state = .paused
            updateNowPlaying()
        }
    }

    // MARK: - Playback

    /// Starts the current track at `basePosition`.
    private func start() {
        guard let item = loaded else { return }
        haltVoices()

        if case .stream(let decoder, _) = item.source.content, primedPosition != basePosition {
            prime(decoder)
            return
        }
        primedPosition = nil

        do {
            try session.activate()
        } catch {
            fail(.session)
            return
        }
        let deck = graph.deck(for: item.source.format)
        do {
            graph.connect(deck, format: item.source.format)
            try graph.start(sampleRate: session.outputInfo.sampleRate)
        } catch {
            fail(.engine)
            return
        }

        let voice = Voice(item, on: deck, start: basePosition, level: level(of: item))
        schedule(voice)
        deck.volume = voice.level
        deck.play()
        self.voice = voice
        loopCount = 0
        outputInfo = session.outputInfo
        state = .playing
        beginListening()
        updateNowPlaying()
        startMonitor()
    }

    private func schedule(_ voice: Voice) {
        voice.schedule { [weak self, weak voice] in
            Task { @MainActor [weak self, weak voice] in
                guard let voice else { return }
                self?.didFinish(voice)
            }
        }
    }

    /// Silences everything and remembers the position.
    private func suspend(as newState: PlaybackState) {
        basePosition = currentTime
        saveListening()
        haltVoices()
        state = newState
        updateNowPlaying()
    }

    /// Save `basePosition` first if it matters. `next` stays usable.
    private func haltVoices() {
        monitor?.cancel()
        monitor = nil
        transition?.voice.halt()
        transition = nil
        outgoing?.voice.halt()
        outgoing = nil
        voice?.halt()
        voice = nil
    }

    private func didFinish(_ finished: Voice) {
        guard finished === voice, state == .playing else { return }
        if transition != nil {
            advance()
        } else {
            playFollowing()
        }
    }

    /// The current track is over and nothing is lined up behind it.
    private func playFollowing() {
        endListening()
        haltVoices()
        guard let place = queue.following else {
            graph.pause()
            basePosition = 0
            state = .paused
            updateNowPlaying()
            return
        }

        queue.move(to: place)
        if case .ready(let item)? = next, item.track.id == queue.current?.id {
            next = nil
            show(item)
            basePosition = 0
            start()
        } else {
            loadCurrent()
        }
    }

    private func show(_ item: LoadedTrack) {
        loaded = item
        sourceInfo = item.source.info
        if currentTrack != item.track { currentTrack = item.track }
    }

    private func fail(_ error: PlaybackError) {
        saveListening()
        haltVoices()
        graph.pause()
        state = .failed(error)
        updateNowPlaying()
    }

    // MARK: - Transitions

    private func startMonitor() {
        monitor?.cancel()
        lastTick = ProcessInfo.processInfo.systemUptime
        monitor = Task { [weak self] in
            while !Task.isCancelled, let delay = self?.tick() {
                try? await Task.sleep(for: .seconds(delay))
            }
        }
    }

    /// Does what is due now. Returns the time until the next call.
    private func tick() -> TimeInterval? {
        guard state == .playing, let voice else { return nil }
        let isMoving = moveLevels(of: voice)
        saveListeningRegularly()
        var delay = isMoving ? Self.frame : Self.idleDelay

        switch voice.item.source.content {
        case .loop:
            // The lock screen counts on its own and would stop at the end of the first loop.
            let count = Int(voice.position / voice.duration)
            if count != loopCount {
                loopCount = count
                updateNowPlaying()
            }
            return delay
        case .stream(let decoder, _):
            let left = decoder.progress.end - voice.position
            guard left > 0 else {
                streamDidRunDry(voice, decoder.progress)
                return Self.frame
            }
            delay = min(delay, max(left, Self.frame))
        case .file:
            break
        }

        if transition == nil { prepareNext(behind: voice) }
        if let transition {
            let left = transition.time - voice.position
            if left <= 0 {
                advance()
                return Self.frame
            }
            delay = min(delay, max(left, 0.002))
        }
        return delay
    }

    private func streamDidRunDry(_ voice: Voice, _ progress: StreamDecoder.Progress) {
        if progress.isLast {
            didFinish(voice)
            return
        }
        saveListening()
        haltVoices()
        basePosition = progress.end
        if progress.hasFailed {
            loaded = nil
            fail(.unreadableSource)
        } else {
            // The network is too slow. Playback goes on by itself when enough has arrived.
            start()
        }
    }

    /// Moves loudness and crossfade one step. Returns false when nothing is in motion.
    private func moveLevels(of voice: Voice) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        let step = 1 - exp(-(now - lastTick) / 0.15)
        lastTick = now

        let target = level(of: voice.item)
        let isGliding = abs(target - voice.level) > 0.001
        voice.level = isGliding ? voice.level + (target - voice.level) * step : target

        guard let outgoing else {
            voice.deck.volume = voice.level
            return isGliding
        }
        // Equal power: the sum of both stays equally loud.
        let progress = outgoing.fade > 0 ? min(1, voice.position / outgoing.fade) : 1
        voice.deck.volume = voice.level * sin(progress * .pi / 2)
        outgoing.voice.deck.volume = outgoing.voice.level * cos(progress * .pi / 2)
        guard progress >= 1 else { return true }
        outgoing.voice.halt()
        self.outgoing = nil
        return isGliding
    }

    private func prepareNext(behind voice: Voice) {
        guard enhancements.joinsTracks, voice.duration > 0, let place = queue.following else { return }
        let track = queue[place]
        let left = voice.duration - voice.position - enhancements.crossfade

        switch next {
        case nil:
            // A download needs more time than a file that is already here.
            guard left <= (track.site != nil ? 60 : 10) else { return }
            if track.id == voice.item.track.id {
                next = .ready(voice.item)
            } else {
                openNext(track, after: voice.item.track)
            }
        case .ready(let item)?:
            if left <= 2 { lineUp(item, place: place, behind: voice) }
        case .loading?, .failed?:
            return
        }
    }

    private func openNext(_ track: Track, after current: Track) {
        next = .loading
        let isMeasured = enhancements.normalization
        nextTask = Task { [weak self] in
            await AudioStreamCache.shared.keep([current, track])
            let source = try? await AudioSourceLoader.load(track, isComplete: true)
            var gain: Double?
            if isMeasured, let url = source?.fileURL {
                gain = await LoudnessMeter.gain(of: track, at: url)
            }
            guard !Task.isCancelled else { return }
            if let source {
                self?.next = .ready(LoadedTrack(track: track, source: source, gain: gain))
            } else {
                self?.next = .failed
            }
        }
    }

    private func lineUp(_ item: LoadedTrack, place: Int, behind voice: Voice) {
        guard graph.isRunning else { return }
        let left = voice.duration - voice.position
        // A track that repeats does not blend into itself.
        let fade = item === voice.item
            ? 0
            : enhancements.fade(from: voice.duration, to: item.source.duration, left: left)
        // The exact end of a stream is not known in advance.
        if fade == 0, voice.item.source.fileURL == nil { return }

        let time = voice.duration - fade
        let clock = voice.origin + time - voice.start
        let incoming: Voice
        if fade == 0, item.source.format == voice.item.source.format, level(of: item) == level(of: voice.item) {
            // One node plays both files without losing a sample in between.
            incoming = Voice(item, on: voice.deck, start: 0, origin: clock, level: voice.level)
            schedule(incoming)
        } else {
            // The second deck is busy until the previous crossfade is over.
            guard outgoing == nil else { return }
            let deck = graph.deck(besides: voice.deck)
            graph.connect(deck, format: item.source.format)
            incoming = Voice(item, on: deck, start: 0, level: level(of: item))
            schedule(incoming)
            deck.volume = fade > 0 ? 0 : incoming.level
            deck.play(when: voice.deck, shows: clock)
        }
        transition = Transition(voice: incoming, place: place, time: time, fade: fade)
    }

    /// The next track has become the audible one. With a crossfade this is where the fade begins.
    private func advance() {
        guard let transition, let previous = voice else { return }
        endListening()
        self.transition = nil
        next = nil
        voice = transition.voice
        if previous.deck !== transition.voice.deck {
            outgoing = (previous, transition.fade)
        }
        queue.move(to: transition.place)
        show(transition.voice.item)
        beginListening()
        updateNowPlaying()
    }

    /// Forgets the prepared track, because the queue or the settings have changed.
    private func disarm() {
        nextTask?.cancel()
        nextTask = nil
        next = nil
        guard let transition, let voice else { return }
        if transition.voice.deck === voice.deck {
            // A node cannot drop only the last of its files.
            self.transition = nil
            basePosition = currentTime
            start()
        } else {
            transition.voice.halt()
            self.transition = nil
        }
    }

    // MARK: - Play history

    private func beginListening() {
        guard let track = currentTrack, track.source != .testTone else { return }
        if listening == nil { listening = ListeningSession(track: track, startedAt: Date()) }
        if audibleSince == nil { audibleSince = ProcessInfo.processInfo.systemUptime }
    }

    private func saveListening() {
        guard let since = audibleSince, var session = listening else { return }
        session.seconds += ProcessInfo.processInfo.systemUptime - since
        audibleSince = nil
        listening = session
        onListen?(session)
    }

    /// iOS may end the app at any time, so a long track is not saved only when it is over.
    private func saveListeningRegularly() {
        guard let since = audibleSince, ProcessInfo.processInfo.systemUptime - since > 30 else { return }
        saveListening()
        beginListening()
    }

    private func endListening() {
        saveListening()
        listening = nil
    }

    // MARK: - System events

    private func handle(_ event: AudioSessionController.Event) {
        switch event {
        case .interruptionBegan:
            if state == .playing {
                suspend(as: .interrupted)
            } else if state == .preparing {
                pause()
            } else if state == .failed(.session) {
                // The hardware change of an incoming call can arrive before the interruption itself.
                state = .interrupted
            }

        case .interruptionEnded(let shouldResume):
            guard state == .interrupted || state == .failed(.session) else { return }
            if shouldResume { resume() } else { pause() }

        case .outputLost:
            pause()
            outputInfo = session.outputInfo

        case .outputChanged:
            outputInfo = session.outputInfo

        case .engineConfigurationChanged:
            guard !graph.isRunning else { return }
            let continues = state == .playing && !session.hasJustLostExternalOutput
            if continues {
                basePosition = currentTime
            } else if state == .playing {
                pause()
            }
            haltVoices()
            graph.rebuild()
            if continues { start() }
            outputInfo = session.outputInfo

        case .servicesReset:
            pause()
            haltVoices()
            graph.rebuild()
            // Sources hold references into the old audio server.
            if state == .paused, let track = currentTrack {
                load(track, at: basePosition, starts: false)
            }
        }
    }

    private func handle(_ command: NowPlayingController.Command) {
        switch command {
        case .play: resume()
        case .pause: pause()
        case .togglePlayPause: togglePlayPause()
        case .next: skipForward()
        case .previous: skipBack()
        case .seek(let time): seek(to: time)
        case .setRepeat(let mode): setRepeat(mode)
        case .setShuffle(let isOn):
            // The system knows only on and off. A smart order that already runs stays.
            if isOn != (queue.shuffle != .off) { setShuffle(isOn ? .normal : .off) }
        }
    }
}
