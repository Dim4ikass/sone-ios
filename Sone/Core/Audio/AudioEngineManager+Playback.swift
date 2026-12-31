import Foundation

/// Starts and ends the voices on the decks, and gives them their level.
extension AudioEngineManager {
    // MARK: - Playback

    /// Starts the current track at `basePosition`.
    func start() {
        guard let item = loaded else { return }
        onWillPlay?()
        waitsForSimilar = false
        // A transport pause leaves the node at the next sample. Seeking, changing
        // tracks and hardware interruptions all invalidate that schedule.
        let retained = state == .paused && voice?.item === item ? voice : nil
        if retained == nil {
            haltVoices()
            if case .stream(let decoder, _) = item.source.content, primedPosition != basePosition {
                prime(decoder)
                return
            }
        }
        primedPosition = nil

        do {
            try session.activate()
        } catch {
            fail(.session, because: error)
            return
        }
        let deck = retained?.deck ?? graph.deck(for: item.source.format)
        do {
            graph.connect(deck, format: item.source.format)
            try graph.start(sampleRate: session.outputInfo.sampleRate)
        } catch {
            fail(.engine, because: error)
            return
        }

        if retained == nil {
            let voice = Voice(item, on: deck, start: basePosition, level: level(of: item))
            schedule(voice)
            deck.volume = voice.level
            self.voice = voice
        }
        deck.play()
        outgoing?.voice.deck.play()
        outputInfo = session.outputInfo
        state = .playing
        beginListening()
        updateNowPlaying()
        startMonitor()
    }

    func schedule(_ voice: Voice) {
        voice.schedule { [weak self, weak voice] in
            Task { @MainActor [weak self, weak voice] in
                guard let voice else { return }
                self?.didFinish(voice)
            }
        }
    }

    /// Silences everything and remembers the position.
    func suspend(as newState: PlaybackState) {
        if newState == .paused, graph.isRunning, let voice {
            monitor?.cancel()
            monitor = nil
            voice.deck.pause()
            outgoing?.voice.deck.pause()
            // A second deck scheduled against absolute host time would start
            // too early after the pause. Re-arm it from the cached next track.
            if let transition, transition.voice.deck !== voice.deck {
                transition.voice.halt()
                self.transition = nil
            }
            basePosition = currentTime
        } else {
            basePosition = currentTime
            haltVoices()
        }
        saveListening()
        state = newState
        updateNowPlaying()
    }

    /// Save `basePosition` first if it matters. `next` stays usable.
    func haltVoices() {
        monitor?.cancel()
        monitor = nil
        transition?.voice.halt()
        transition = nil
        outgoing?.voice.halt()
        outgoing = nil
        voice?.halt()
        voice = nil
    }

    func didFinish(_ finished: Voice) {
        guard finished === voice else { return }
        // A last-sample callback may already be on the main queue at pause.
        if state == .paused { haltVoices(); return }
        guard state == .playing else { return }
        if transition != nil {
            advance()
        } else {
            playFollowing()
        }
    }

    /// The current track is over and nothing is lined up behind it.
    func playFollowing() {
        endListening()
        haltVoices()
        guard !stopsAfterTrack else { return endQueue() }
        guard let place = queue.following else {
            if !waitForSimilar() { endQueue() }
            return
        }

        queue.move(to: place)
        if case .ready(let item)? = next, item.track.hasSameAudio(as: queue.current) {
            next = nil
            basePosition = 0
            show(item)
            start()
        } else {
            loadCurrent()
        }
    }

    func endQueue() {
        preparationInterrupted = false
        graph.pause()
        basePosition = 0
        state = .paused
        updateNowPlaying()
        if stopsAfterTrack { onStopAfterTrack?() }
    }

    func show(_ item: LoadedTrack) {
        loaded = item
        sourceInfo = item.source.info
        // A repair may have delivered the cover after the next source was prepared.
        let shown = queue.current.flatMap { $0.hasSameAudio(as: item.track) ? $0 : nil } ?? item.track
        if currentTrack != shown { currentTrack = shown }
        measureGain()
    }

    func fail(_ error: PlaybackError, because cause: Error) {
        DiagnosticLog.shared.add(
            .error, .player, "\(currentTrack?.storedKey ?? "file"): \(error), \(DiagnosticLog.describe(cause))"
        )
        saveListening()
        haltVoices()
        graph.pause()
        state = .failed(error)
        updateNowPlaying()
    }

    // MARK: - Sound

    func apply(_ equalizer: EqualizerSettings, _ enhancements: PlaybackEnhancements) {
        graph.apply(equalizer.active)
        guard enhancements != self.enhancements else { return }
        var before = self.enhancements
        before.normalization = enhancements.normalization
        self.enhancements = enhancements
        // The level alone never touches the prepared track, the volume only glides to its new value.
        if before != enhancements { disarm() }
        measureGain()
        if state == .playing { startMonitor() }
    }

    /// Nothing starts again: the rate changes under the running music.
    func apply(_ speed: PlaybackSpeed) {
        guard speed != self.speed else { return }
        self.speed = speed
        graph.apply(speed)
        // The other deck has an appointment at the old speed. `next` stays, so it is lined up again at once.
        if let transition, let voice, transition.voice.deck !== voice.deck {
            transition.voice.halt()
            self.transition = nil
        }
        if state == .playing { startMonitor() }
        updateNowPlaying()
    }

    /// The factor that brings a track to the common level.
    func level(of item: LoadedTrack) -> Double {
        enhancements.normalization ? pow(10, (item.gain ?? 0) / 20) : 1
    }

    /// The track plays at its own level until the result is there, then it glides to the common one. A stream is
    /// measured when the rest of it has arrived.
    func measureGain() {
        measureTask?.cancel()
        guard enhancements.normalization, let item = loaded, item.gain == nil else { return }
        measureTask = Task { [weak self] in
            let track = item.track
            var gain = await LoudnessMeter.storedGain(of: track)
            if gain == nil {
                var url = item.source.fileURL
                if url == nil { url = await AudioStreamCache.shared.loadedFile(for: track) }
                guard let url, !Task.isCancelled else { return }
                gain = await LoudnessMeter.gain(of: track, at: url)
            }
            guard !Task.isCancelled else { return }
            item.gain = gain
            if let self, state == .playing { startMonitor() }
        }
    }
}
