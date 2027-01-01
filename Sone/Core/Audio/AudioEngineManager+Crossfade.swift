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

        if voice.position - voice.start > 3 { limits.didPlay() }
        if voice.position > 5 { requestSimilar() }
        if transition == nil { prepareNext(behind: voice) }
        cacheNext(behind: voice)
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
        let progress = outgoing.fade > 0 ? voice.position / outgoing.fade : 1
        let (rise, fall) = TransitionTiming.levels(at: progress, curve: outgoing.curve)
        voice.deck.volume = voice.level * rise
        outgoing.voice.deck.volume = outgoing.voice.level * fall
        guard progress >= 1 else { return true }
        outgoing.voice.halt()
        self.outgoing = nil
        return isGliding
    }

    func stopPrefetch() {
        ahead?.task.cancel()
        ahead = nil
    }

    /// Over free Wi-Fi the next track comes to the disk while the current one still plays. A tap on "next" then opens a file.
    /// Whoever hurries through the queue loads nothing, and a track that is played always goes first.
    private func cacheNext(behind voice: Voice) {
        guard !stopsAfterTrack, next == nil, voice.position - voice.start > 3 * speed.rate,
              let place = queue.skipTarget else { return }
        let track = queue[place]
        guard !track.hasSameAudio(as: ahead?.track), !track.hasSameAudio(as: voice.item.track), track.site != nil else { return }
        guard NetworkStatus.shared.isUnmeteredWiFi || NetworkStatus.shared.canWarmCellular,
              !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
        ahead?.task.cancel()
        let following = place + 1 < queue.positions.count ? queue[place + 1] : nil
        ahead = (track, Task(priority: .utility) {
            do {
                try await AudioStreamCache.shared.cacheAhead(track, nextInQueue: true)
                if let following, following.site != nil, !following.hasSameAudio(as: track) {
                    try await AudioStreamCache.shared.prepareAddress(following)
                }
            } catch { return }
        })
    }

    private func prepareNext(behind voice: Voice) {
        guard enhancements.joinsTracks, !stopsAfterTrack, voice.duration > 0, let place = queue.following else { return }
        let track = queue[place]
        let left = voice.duration - voice.position - enhancements.crossfade

        switch next {
        case nil:
            guard TransitionTiming.isTimeToOpen(left: left, isOnline: track.site != nil) else { return }
            // One stream cannot play its end and its beginning at the same time.
            if track.hasSameAudio(as: voice.item.track), voice.item.source.fileURL != nil {
                next = .ready(voice.item)
            } else {
                openNext(track, after: voice.item.track)
            }
        case .ready(let item)?:
            guard track.hasSameAudio(as: item.track) else { return disarm() }
            if left <= 2 * speed.rate { lineUp(item, place: place, behind: voice) }
        case .loading?, .failed?:
            return
        }
    }

    private func openNext(_ track: Track, after current: Track) {
        stopPrefetch()
        next = .loading
        let isMeasured = enhancements.normalization
        let repair = repair
        nextTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            await AudioStreamCache.shared.keep([current, track])
            guard !Task.isCancelled else { return }
            var result = await Result { try await AudioSourceLoader.load(track, isComplete: true) }
            // There is time enough for a repair, so the listener does not notice it.
            if case .failure(let error) = result, !Task.isCancelled, let repair, await repair(track, error) {
                result = await Result { try await AudioSourceLoader.load(track, isComplete: true) }
            }
            var gain: Double?
            if isMeasured, let url = (try? result.get())?.fileURL {
                gain = await LoudnessMeter.gain(of: track, at: url)
            }
            guard !Task.isCancelled else { return }
            switch result {
            case .success(let source):
                self?.next = .ready(LoadedTrack(track: track, source: source, gain: gain))
            case .failure(let error):
                DiagnosticLog.shared.add(.warning, .player, "next, \(track.storedKey ?? "file"): \(DiagnosticLog.describe(error))")
                self?.next = .failed
            }
        }
    }

    private func lineUp(_ item: LoadedTrack, place: Int, behind voice: Voice) {
        guard graph.isRunning else { return }
        let left = voice.duration - voice.position
        let fade = TransitionTiming.fade(
            enhancements.crossfade, from: voice.duration, to: item.source.duration, left: left,
            isSameTrack: item.track.hasSameAudio(as: voice.item.track)
        )
        var decoded: (end: TimeInterval, isLast: Bool)?
        if case .stream(let decoder, _) = voice.item.source.content {
            let progress = decoder.progress
            decoded = (progress.end, progress.isLast)
        }
        // The next tick knows more about a stream.
        guard let end = TransitionTiming.end(estimated: voice.duration, decoded: decoded, fade: fade) else { return }

        let time = end - fade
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
        guard transition.place == queue.following,
              transition.voice.item.track.hasSameAudio(as: queue[transition.place]) else {
            playFollowing()
            return
        }
        endListening()
        self.transition = nil
        next = nil
        if transition.startsByHand { transition.voice.deck.play() }
        voice = transition.voice
        if previous.deck !== transition.voice.deck {
            outgoing = (previous, transition.fade, CrossfadeCurve.saved())
        }
        queue.move(to: transition.place)
        show(transition.voice.item)
        beginListening()
        updateNowPlaying()
        if radioSource != nil { requestSimilar() }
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
            if state == .playing { start() } else { haltVoices() }
        } else {
            transition.voice.halt()
            self.transition = nil
        }
    }
}
