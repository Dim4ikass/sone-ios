import Foundation

/// The playing order: jumps, shuffle and repeat.
extension AudioEngineManager {
    // MARK: - Queue

    /// Plays the track at a place of the playing order.
    func jump(to place: Int) {
        guard queue.playingOrder.indices.contains(place), place != queue.index else { return }
        queue.move(to: place, isBack: place < queue.index)
        loadCurrent()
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
        disarm()
        updateNowPlaying()
    }
}
