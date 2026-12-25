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
            let remaining = max(0, queue.playingOrder.count - 1 - queue.index)
            guard remaining <= Self.radioRefillThreshold else { return }
            let marker = "radio:\(queue.playingOrder.count):\(seed.id)"
            guard autoplayTask == nil, autoplaySeed != marker else { return }
            autoplaySeed = marker
            let known = queue.list
            autoplayTask = Task { [weak self] in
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
            let found = await findSimilar(seed, known)
            guard !Task.isCancelled else { return }
            self?.add(found, behind: seed)
        }
    }

    /// The last track is over. Returns false when nothing can follow.
    func waitForSimilar() -> Bool {
        // A search that found nothing gets a second chance, the network may be back.
        if autoplayTask == nil { autoplaySeed = nil }
        requestSimilar()
        guard autoplayTask != nil else { return false }
        waitsForSimilar = true
        basePosition = 0
        startsWhenReady = true
        state = .preparing
        updateNowPlaying()
        return true
    }

    func stopAutoplay() {
        autoplayTask?.cancel()
        autoplayTask = nil
        autoplaySeed = nil
        waitsForSimilar = false
    }

    private func appendRadio(_ tracks: [Track], for source: RadioSource) {
        autoplayTask = nil
        let waited = waitsForSimilar
        waitsForSimilar = false
        if radioSource == source, queue.repeatMode == .off {
            let existing = Set(queue.list.map(\.id))
            let additions = tracks.filter { !existing.contains($0.id) }
            for track in additions { queue.append(track) }
            if !additions.isEmpty { followingChanged() }
        }
        guard waited else { return }
        guard let place = queue.following else { return endQueue() }
        queue.move(to: place)
        guard let track = queue.current else { return }
        load(track, starts: startsWhenReady)
    }

    private func add(_ tracks: [Track], behind seed: Track) {
        autoplayTask = nil
        let waited = waitsForSimilar
        waitsForSimilar = false
        // The user has gone on to something else in the meantime.
        if currentTrack?.id == seed.id, queue.following == nil, queue.repeatMode == .off {
            for track in tracks { queue.append(track) }
            if !tracks.isEmpty { followingChanged() }
        }
        guard waited else { return }
        guard let place = queue.following else { return endQueue() }
        queue.move(to: place)
        guard let track = queue.current else { return }
        load(track, starts: startsWhenReady)
    }
}
