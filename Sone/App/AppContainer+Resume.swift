import Foundation

/// The player comes back as it was left: the same queue, the same second, but silent until somebody presses play.
extension AppContainer {
    /// Keep the last playable queue. Teardown must not overwrite it with an empty one.
    func endPlaybackForTermination() {
        rememberPlayback()
        isPlaybackRestored = false
        radio.stop()
        audio.stop()
    }

    func connectMemory() {
        // Pause, another track, a jump, shuffle and repeat all change the engine. The values follow right after the call.
        audio.objectWillChange.sink { [weak self] _ in self?.rememberSoon() }.store(in: &cancellables)
        radio.objectWillChange.sink { [weak self] _ in self?.rememberSoon() }.store(in: &cancellables)
        audio.onProgress = { [weak self] in self?.rememberPlayback() }
        Task { [weak self] in await self?.restorePlayback() }
    }

    private func rememberSoon() {
        guard memoryTask == nil else { return }
        memoryTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            // The songs in the middle of a series of skips are not worth a file.
            await self?.audio.waitForSkips()
            self?.memoryTask = nil
            self?.rememberPlayback()
        }
    }

    /// Also called when the app goes to the background, where it may end without a word.
    func rememberPlayback() {
        // Before the last state was read there is nothing worth keeping.
        guard isPlaybackRestored else { return }
        let queue = audio.queue.memory
        if queue != rememberedQueue {
            rememberedQueue = queue
            // One after another, so that an older queue never replaces a newer one.
            let last = queueTask
            queueTask = Task.detached(priority: .utility) {
                await last?.value
                PlaybackMemory.save(queue)
            }
        }
        let place = PlaybackMemory.Place(
            trackID: audio.currentTrack?.id, position: audio.currentTrack == nil ? 0 : audio.currentTime, station: radio.station
        )
        guard place != rememberedPlace else { return }
        rememberedPlace = place
        PlaybackMemory.save(place.trackID == nil && place.station == nil ? nil : place)
    }

    private func restorePlayback() async {
        defer { isPlaybackRestored = true }
        guard let place = PlaybackMemory.place() else { return }
        let memory = await Task.detached(priority: .userInitiated) { PlaybackMemory.queue() }.value
        var queue: PlaybackQueue?
        if let memory, let found = try? await LibraryDatabase.shared.tracks(memory.list.map(\.id)) {
            queue = PlaybackQueue(memory, tracks: Dictionary(found.map { ($0.id, $0) }) { first, _ in first })
        }
        if queue?.current?.id != place.trackID, let id = place.trackID,
           let track = try? await LibraryDatabase.shared.tracks([id]).first {
            // The place is written more often than the queue. The track that was heard last counts.
            queue?.select(id)
            if queue?.current?.id != id {
                var single = PlaybackQueue()
                single.start([track], at: 0)
                queue = single
            }
        }
        // Nobody has played anything yet. Written again, the place would look newer than that of another device.
        rememberedPlace = place
        // Whoever was faster than this has started something else.
        guard audio.currentTrack == nil, radio.station == nil else { return }
        if let queue { audio.restore(queue, at: queue.current?.id == place.trackID ? place.position : 0) }
        if let station = place.station { radio.restore(station) }
    }
}
