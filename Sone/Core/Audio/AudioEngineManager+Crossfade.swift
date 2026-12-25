import AVFoundation

/// Opens the next track in time and leads over to it, with or without a crossfade.
extension AudioEngineManager {
    // MARK: - Transitions

    func startMonitor() {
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
        reportProgress()
        var delay = isMoving ? Self.frame : Self.idleDelay

        switch voice.item.source.content {
        case .stream(let decoder, _):
            let left = decoder.progress.end - voice.position
            guard left > 0 else {
                streamDidRunDry(voice, decoder.progress)
                return Self.frame
            }
            delay = min(delay, max(left / speed.rate, Self.frame))
        case .file:
            break
        }

        if voice.position > 5 { requestSimilar() }
        if transition == nil { prepareNext(behind: voice) }
        if let transition {
            let left = transition.time - voice.position
            if left <= 0 {
                advance()
                return Self.frame
            }
            delay = min(delay, max(left / speed.rate, 0.002))
        }
        return delay
    }

    /// Moves loudness and crossfade one step. Returns false when nothing is in motion.
    private func moveLevels(of voice: Voice) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        // After an idle time the first step must not be a jump.
        let step = 1 - exp(-min(now - lastTick, 0.05) / Self.glide)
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
        guard enhancements.joinsTracks, !stopsAfterTrack, voice.duration > 0, let place = queue.following else { return }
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
            if left <= 2 * speed.rate { lineUp(item, place: place, behind: voice) }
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
        var startsByHand = false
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
            // An appointment is a time of the listener. It is certain only while a second is a second of the track.
            startsByHand = speed.rate != 1
            if !startsByHand { deck.play(when: voice.deck, shows: clock) }
        }
        transition = Transition(voice: incoming, place: place, time: time, fade: fade, startsByHand: startsByHand)
    }

    /// The next track has become the audible one. With a crossfade this is where the fade begins.
    func advance() {
        guard let transition, let previous = voice else { return }
        endListening()
        self.transition = nil
        next = nil
        if transition.startsByHand { transition.voice.deck.play() }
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
    func disarm() {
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
}
