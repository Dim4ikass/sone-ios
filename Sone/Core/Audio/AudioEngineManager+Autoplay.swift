import Foundation

/// Music without an end: similar tracks come behind the last one of the queue, and radio streams refill ahead of time.
extension AudioEngineManager {
    private static let radioRefillThreshold = 3

    /// Starts a continuous track or artist radio queue.
    func playRadio(_ tracks: [Track], source: RadioSource) {
        guard let first = tracks.first else { return }
        stopAutoplay()
        radioSource = source
        if queue.shuffle != .off { queue.setShuffle(.off) }
        queue.start(tracks, at: 0)
        limits.didPlay()
        load(first)
        requestSimilar()
    }

    func setAutoplay(_ isOn: Bool) {
        autoplays = isOn
        if !isOn, radioSource == nil, waitsForSimilar {
            stopAutoplay()
            endQueue()
        } else if !isOn, radioSource == nil {
            stopAutoplay()
        }
    }

    /// Starts early, so that the next track can be loaded in time and the "next" button works.
    func requestSimilar() {
        if let radioSource, let findRadioMore {
            guard !stopsAfterTrack, queue.repeatMode == .off, let seed = currentTrack else { return }
            let remaining = max(0, queue.positions.count - 1 - queue.index)
            guard remaining <= Self.radioRefillThreshold else { return }
            let marker = "radio:\(queue.positions.count):\(seed.id)"
            guard autoplayTask == nil, autoplaySeed != marker else { return }
            autoplaySeed = marker
            let known = queue.list
            autoplayTask = Task { [weak self] in
                guard !Task.isCancelled else { return }
                let found = await findRadioMore(radioSource, seed, known)
                guard !Task.isCancelled else { return }
                self?.appendRadio(found, for: radioSource)
            }
            return
        }

        guard autoplays, !stopsAfterTrack, queue.repeatMode == .off, queue.following == nil, let findSimilar,
              let seed = currentTrack, autoplaySeed != seed.id else { return }
        autoplaySeed = seed.id
        let known = queue.list
        autoplayTask?.cancel()
        autoplayTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let found = await findSimilar(seed, known)
            guard !Task.isCancelled else { return }
            self?.add(found, behind: seed)
        }
    }

    /// The last track ended or was hidden during radio playback. Returns false when nothing can follow.
    func waitForSimilar() -> Bool {
        // A search that found nothing gets a second chance, the network may be back.
        if autoplayTask == nil { autoplaySeed = nil }
        requestSimilar()
        guard autoplayTask != nil else { return false }
        // A hidden track may still be playing or opening. Neither may outlive the wait.
        startsWhenReady = isActive
        loadTask?.cancel()
        loadTask = nil
        endListening()
        haltVoices()
        disarm()
        waitsForSimilar = true
        basePosition = 0
        state = .preparing
        updateNowPlaying()
        return true
    }

    /// A manual queue edit or repeat change can supply the next track before the search returns.
    func finishWaitingForSimilar() {
        guard waitsForSimilar else { return }
        stopAutoplay()
        guard let place = queue.following else { return endQueue() }
        queue.move(to: place)
        load(queue[place], starts: startsWhenReady)
    }

    func stopAutoplay() {
        autoplayTask?.cancel()
        autoplayTask = nil
        autoplaySeed = nil
        waitsForSimilar = false
    }

    private func appendRadio(_ tracks: [Track], for source: RadioSource) {
        autoplayTask = nil
        if radioSource == source, queue.repeatMode == .off {
            let existing = Set(queue.list.map(\.id))
            let additions = tracks.filter { !existing.contains($0.id) }
            for track in additions { queue.append(track) }
            if !waitsForSimilar, !additions.isEmpty { followingChanged() }
        }
        finishWaitingForSimilar()
    }

    private func add(_ tracks: [Track], behind seed: Track) {
        autoplayTask = nil
        // The user has gone on to something else in the meantime.
        if currentTrack?.id == seed.id, queue.following == nil, queue.repeatMode == .off {
            for track in tracks { queue.append(track) }
            if !waitsForSimilar, !tracks.isEmpty { followingChanged() }
        }
        finishWaitingForSimilar()
    }
}
