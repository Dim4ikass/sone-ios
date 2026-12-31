import Foundation

/// The playing order: jumps, shuffle and repeat.
extension AudioEngineManager {
    // MARK: - Queue

    /// Plays the track at a place of the playing order.
    func jump(to place: Int) {
        guard queue.positions.indices.contains(place), place != queue.index else { return }
        skip(to: place, isBack: place < queue.index)
    }

    /// Starts the track when nothing else is there.
    func playNext(_ track: Track) {
        guard currentTrack != nil else { return play(track, in: [track]) }
        queue.insertNext(track)
        followingChanged()
    }

    func enqueue(_ track: Track) {
        guard currentTrack != nil else { return play(track, in: [track]) }
        queue.append(track)
        followingChanged()
    }

    /// Drag and drop in the queue.
    func moveInQueue(from places: IndexSet, to target: Int) {
        editQueue { $0.move(from: places, to: target) }
    }

    func removeFromQueue(_ track: Track) {
        guard track.id != currentTrack?.id else { return }
        editQueue { $0.remove(track.id) }
    }

    /// The current track plays on. Autoplay does not fill the queue again before the track is over.
    func clearQueue() {
        guard queue.list.count > 1 else { return }
        radioSource = nil
        // Whoever waits for the search still gets its result.
        if !waitsForSimilar {
            autoplayTask?.cancel()
            autoplayTask = nil
            autoplaySeed = currentTrack?.id
        }
        editQueue { $0.removeOthers() }
    }

    /// The next track is often the same as before. Then it stays lined up, and nothing is interrupted.
    private func editQueue(_ change: (inout PlaybackQueue) -> Void) {
        let before = queue.following.map { queue[$0] }
        change(&queue)
        let place = queue.following
        guard let place, queue[place].hasSameAudio(as: before) else { return followingChanged() }
        transition?.place = place
        updateNowPlaying()
    }

    /// Covers that were found while the tracks were in the queue.
    func show(covers: [Track.ID: String]) {
        queue.show(covers: covers)
        if let id = currentTrack?.id, let address = covers[id] { currentTrack?.coverURL = address }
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
    func requestSmartOrder() {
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

    func followingChanged() {
        if let ahead, !ahead.track.hasSameAudio(as: queue.skipTarget.map({ queue[$0] })) { stopPrefetch() }
        disarm()
        updateNowPlaying()
    }
}
