import AVFoundation
import Combine

/// Plays tracks through `AVAudioEngine` and keeps the lock screen in sync.
///
/// Signal path: `playerNode -> effectNodes -> mainMixerNode -> output`.
/// The equalizer of step 3 only has to be returned from `makeEffectNodes()`.
@MainActor
final class AudioEngineManager: ObservableObject {
    @Published private(set) var state: PlaybackState = .idle
    @Published private(set) var currentTrack: Track?
    @Published private(set) var queue: [Track] = []
    @Published private(set) var sourceInfo: SourceInfo?
    @Published private(set) var outputInfo = OutputInfo()
    /// Grows with every jump, so that a paused progress bar redraws.
    @Published private(set) var seekCount = 0
    /// False when the user pressed pause while the track was still loading.
    @Published private var startsWhenReady = false

    /// Supplies localized texts and artwork for the lock screen.
    var presentation: ((Track) -> TrackPresentation)?

    private let session = AudioSessionController()
    private let nowPlaying = NowPlayingController()

    private var engine = AVAudioEngine()
    private var playerNode = AVAudioPlayerNode()
    private var effectNodes: [AVAudioNode] = []
    private var connectedFormat: AVAudioFormat?

    private var source: PlayableSource?
    /// Track position at which the current schedule started, or the exact position while paused.
    private var basePosition: TimeInterval = 0
    private var startedAt: TimeInterval = 0
    /// Identifies the current schedule. Callbacks of stopped schedules carry an older number.
    private var scheduleID = 0
    private var loadTask: Task<Void, Never>?
    private var loopTask: Task<Void, Never>?

    init() {
        attachNodes()
        outputInfo = session.outputInfo
        session.onEvent = { [weak self] event in self?.handle(event) }
        nowPlaying.onCommand = { [weak self] command in self?.handle(command) }
    }

    // MARK: - State for the interface

    var isPlaying: Bool { state == .playing }

    /// Play or about to play. Drives the play/pause button, so it reacts at once while a file loads.
    var isActive: Bool { state == .playing || (state == .preparing && startsWhenReady) }

    var duration: TimeInterval { source?.duration ?? currentTrack?.duration ?? 0 }

    var currentTime: TimeInterval {
        guard state == .playing else { return basePosition }
        let time = basePosition + elapsedSinceStart
        guard duration > 0 else { return time }
        if source?.isLoop == true {
            return time.truncatingRemainder(dividingBy: duration)
        }
        return min(time, duration)
    }

    var canSkipForward: Bool { nextTrack != nil }

    private var currentIndex: Int? {
        queue.firstIndex { $0.id == currentTrack?.id }
    }

    private var nextTrack: Track? {
        guard let index = currentIndex, index + 1 < queue.count else { return nil }
        return queue[index + 1]
    }

    // MARK: - Transport

    func playTestTone() {
        play(.testTone, in: [.testTone])
    }

    func play(_ track: Track, in queue: [Track]) {
        self.queue = queue
        load(track)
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
            if source != nil {
                startPlayback()
            } else if let track = currentTrack {
                load(track)
            }
        }
    }

    func pause() {
        switch state {
        case .playing:
            basePosition = currentTime
            haltPlayer()
            // Releases the audio hardware, a silent running engine would drain the battery.
            engine.pause()
            state = .paused
            updateNowPlaying()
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
        haltPlayer()
        engine.pause()
        source = nil
        sourceInfo = nil
        currentTrack = nil
        queue = []
        basePosition = 0
        state = .idle
        nowPlaying.clear()
    }

    func seek(to time: TimeInterval) {
        guard source != nil else { return }
        basePosition = min(max(0, time), duration)
        seekCount += 1
        if state == .playing {
            startPlayback()
        } else {
            updateNowPlaying()
        }
    }

    func skipForward() {
        guard let track = nextTrack else { return }
        load(track)
    }

    /// Goes to the previous track, or back to the start if the track has been playing for a while.
    func skipBack() {
        guard let index = currentIndex else { return }
        if index == 0 || currentTime > 3 {
            seek(to: 0)
        } else {
            load(queue[index - 1])
        }
    }

    /// Call after a file was deleted.
    func remove(_ track: Track) {
        if currentTrack?.id == track.id {
            stop()
        } else {
            queue.removeAll { $0.id == track.id }
            updateNowPlaying()
        }
    }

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
                canSkipForward: canSkipForward
            )
        )
    }

    // MARK: - Loading

    private func load(_ track: Track) {
        loadTask?.cancel()
        haltPlayer()
        source = nil
        sourceInfo = nil
        currentTrack = track
        basePosition = 0
        startsWhenReady = true
        state = .preparing
        updateNowPlaying()

        loadTask = Task { [weak self] in
            let result: Result<PlayableSource, Error>
            do {
                result = .success(try await AudioSourceLoader.load(track))
            } catch {
                result = .failure(error)
            }
            guard !Task.isCancelled else { return }
            self?.finishLoading(result)
        }
    }

    private func finishLoading(_ result: Result<PlayableSource, Error>) {
        switch result {
        case .success(let loaded):
            source = loaded
            sourceInfo = loaded.info
            if startsWhenReady {
                startPlayback()
            } else {
                state = .paused
                updateNowPlaying()
            }
        case .failure:
            fail(.unreadableSource)
        }
    }

    // MARK: - Engine

    /// Audio units between the player and the mixer, in signal order. Must return new instances,
    /// because the engine is rebuilt when the audio hardware changes.
    private func makeEffectNodes() -> [AVAudioNode] {
        []
    }

    private func attachNodes() {
        effectNodes = makeEffectNodes()
        engine.attach(playerNode)
        effectNodes.forEach { engine.attach($0) }
    }

    private func connectNodes(format: AVAudioFormat) {
        guard connectedFormat != format else { return }
        engine.stop()
        let chain: [AVAudioNode] = [playerNode] + effectNodes + [engine.mainMixerNode]
        for (upstream, downstream) in zip(chain, chain.dropFirst()) {
            engine.disconnectNodeOutput(upstream)
            engine.connect(upstream, to: downstream, format: format)
        }
        connectedFormat = format
    }

    private func rebuildEngine() {
        haltPlayer()
        engine.stop()
        engine = AVAudioEngine()
        playerNode = AVAudioPlayerNode()
        connectedFormat = nil
        attachNodes()
    }

    /// Starts `source` at `basePosition`.
    private func startPlayback() {
        guard let source else { return }
        haltPlayer()

        do {
            try session.activate()
        } catch {
            fail(.session)
            return
        }

        connectNodes(format: source.format)
        do {
            if !engine.isRunning {
                engine.prepare()
                try engine.start()
            }
        } catch {
            fail(.engine)
            return
        }

        schedule(source, from: basePosition)
        playerNode.play()
        startedAt = ProcessInfo.processInfo.systemUptime
        outputInfo = session.outputInfo
        state = .playing
        updateNowPlaying()
        if source.isLoop { refreshNowPlayingOnEveryLoop() }
    }

    private func schedule(_ source: PlayableSource, from time: TimeInterval) {
        switch source.content {
        case .loop(let buffer):
            if let tail = buffer.tail(from: time) {
                playerNode.scheduleBuffer(tail, at: nil, options: [], completionHandler: nil)
            }
            playerNode.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)

        case .file(let file):
            let rate = file.processingFormat.sampleRate
            let startFrame = min(max(0, AVAudioFramePosition(time * rate)), file.length - 1)
            let frameCount = AVAudioFrameCount(file.length - startFrame)
            let id = scheduleID
            playerNode.scheduleSegment(
                file,
                startingFrame: startFrame,
                frameCount: frameCount,
                at: nil,
                completionCallbackType: .dataPlayedBack
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.segmentDidFinish(id: id)
                }
            }
        }
    }

    /// Stops the player and invalidates its callbacks. Save `basePosition` first if it matters.
    private func haltPlayer() {
        scheduleID += 1
        loopTask?.cancel()
        loopTask = nil
        if connectedFormat != nil { playerNode.stop() }
    }

    private func segmentDidFinish(id: Int) {
        guard id == scheduleID, state == .playing else { return }
        if let track = nextTrack {
            load(track)
        } else {
            haltPlayer()
            engine.pause()
            basePosition = 0
            state = .paused
            updateNowPlaying()
        }
    }

    private func fail(_ error: PlaybackError) {
        haltPlayer()
        engine.pause()
        state = .failed(error)
        updateNowPlaying()
    }

    /// Seconds since `playerNode.play()`. The render clock is exact, but it is gone once the engine
    /// has been stopped by the system. The wall clock covers that case.
    private var elapsedSinceStart: TimeInterval {
        if engine.isRunning,
           let nodeTime = playerNode.lastRenderTime, nodeTime.isSampleTimeValid,
           let playerTime = playerNode.playerTime(forNodeTime: nodeTime),
           playerTime.isSampleTimeValid, playerTime.sampleRate > 0 {
            return max(0, Double(playerTime.sampleTime) / playerTime.sampleRate)
        }
        return max(0, ProcessInfo.processInfo.systemUptime - startedAt)
    }

    /// The lock screen counts on its own and would stop at the end of the first loop.
    private func refreshNowPlayingOnEveryLoop() {
        loopTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let remaining = self?.timeUntilLoopRestart else { return }
                try? await Task.sleep(for: .seconds(remaining + 0.05))
                guard !Task.isCancelled else { return }
                self?.updateNowPlaying()
            }
        }
    }

    private var timeUntilLoopRestart: TimeInterval {
        max(0.5, duration - currentTime)
    }

    // MARK: - System events

    private func handle(_ event: AudioSessionController.Event) {
        switch event {
        case .interruptionBegan:
            if state == .playing {
                basePosition = currentTime
                haltPlayer()
                state = .interrupted
                updateNowPlaying()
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
            guard !engine.isRunning else { return }
            let continues = state == .playing && !session.hasJustLostExternalOutput
            if continues {
                basePosition = currentTime
            } else if state == .playing {
                pause()
            }
            rebuildEngine()
            if continues { startPlayback() }
            outputInfo = session.outputInfo

        case .servicesReset:
            pause()
            rebuildEngine()
            // Sources hold references into the old audio server, the next play opens them again.
            reloadSourceKeepingPosition()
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
        }
    }

    private func reloadSourceKeepingPosition() {
        guard let track = currentTrack, state == .paused else { return }
        let position = basePosition
        load(track)
        basePosition = position
        startsWhenReady = false
    }
}
