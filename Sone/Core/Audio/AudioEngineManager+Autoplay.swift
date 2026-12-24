import Foundation

/// Music without an end: similar tracks come behind the last one of the queue.
extension AudioEngineManager {
    func setAutoplay(_ isOn: Bool) {
        autoplays = isOn
        if !isOn, waitsForSimilar {
            stopAutoplay()
            endQueue()
        } else if !isOn {
            stopAutoplay()
        }
    }

    /// Starts early, so that the next track can be loaded in time and the "next" button works.
    func requestSimilar() {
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
