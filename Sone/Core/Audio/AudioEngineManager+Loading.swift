import Foundation

/// Opens the current track and fills the first buffers of a stream.
extension AudioEngineManager {
    // MARK: - Loading

    func loadCurrent() {
        guard let track = queue.current else { return }
        load(track)
    }

    func load(_ track: Track, at position: TimeInterval = 0, starts: Bool = true, reconnecting: Bool = false,
              prepared: LoadedTrack? = nil) {
        if !reconnecting { networkAttempt = 0 }
        if starts {
            preparationInterrupted = false
            stoppedBySystem = false
            onWillPlay?()
        }
        skipTask?.cancel()
        skipTask = nil
        loadTask?.cancel()
        stopPrefetch()
        waitsForSimilar = false
        endListening()
        haltVoices()
        disarm()
        loaded = nil
        sourceInfo = SourceInfo(expecting: track)
        basePosition = position
        currentTrack = track
        startsWhenReady = starts
        state = .preparing
        updateNowPlaying()
        if radioSource != nil { requestSimilar() }

        let isMeasured = enhancements.normalization
        loadTask = Task(priority: .userInitiated) { [weak self] in
            guard !Task.isCancelled else { return }
            await AudioStreamCache.shared.keep([track])
            guard !Task.isCancelled else { return }
            if let prepared {
                // Use the current queue metadata even if artwork arrived after prefetch.
                self?.finishLoading(LoadedTrack(track: track, source: prepared.source, gain: prepared.gain))
                return
            }
            // A known gain applies from the first sample. Without normalization nothing waits for the
            // database, which may be busy with a scan. Both answers are on their way at the same time.
            async let known: Double? = isMeasured ? await LoudnessMeter.storedGain(of: track) : nil
            let result = await Result { try await AudioSourceLoader.load(track) }
            let gain = await known
            guard !Task.isCancelled else { return }
            switch result {
            case .success(let source): self?.finishLoading(LoadedTrack(track: track, source: source, gain: gain))
            case .failure(let error): self?.recover(from: error)
            }
        }
    }

    private func finishLoading(_ item: LoadedTrack) {
        loaded = item
        sourceInfo = item.source.info
        measureGain()
        if startsWhenReady {
            start()
        } else {
            state = .paused
            updateNowPlaying()
        }
        // A slow library scan must not hold up the first sample of an already downloaded track.
        if item.track.site != nil, item.source.fileURL != nil {
            Task { [weak self, weak item] in
                guard let track = item?.track else { return }
                let platform = await SongResolver.platform(of: track)
                guard let self, let item, loaded === item, sourceInfo.platform != platform else { return }
                sourceInfo.platform = platform
            }
        }
    }

    /// Fills the first buffers of a stream, which takes as long as the network needs.
    func prime(_ decoder: StreamDecoder) {
        let position = basePosition
        loadTask?.cancel()
        startsWhenReady = true
        state = .preparing
        updateNowPlaying()
        loadTask = Task(priority: .userInitiated) { [weak self] in
            let result = await Result { try await decoder.prime(at: position) }
            guard !Task.isCancelled else { return }
            switch result {
            case .success: self?.finishPriming(at: position)
            case .failure(let error): self?.recover(from: decoder.failure ?? error)
            }
        }
    }

    private func finishPriming(at position: TimeInterval) {
        primedPosition = position
        if startsWhenReady {
            start()
        } else {
            state = .paused
            updateNowPlaying()
        }
    }

    func streamDidRunDry(_ voice: Voice, _ progress: StreamDecoder.Progress) {
        if progress.isLast {
            didFinish(voice)
            return
        }
        saveListening()
        haltVoices()
        basePosition = progress.end
        if basePosition - networkResumeAt >= 10 { networkAttempt = 0 }
        if progress.hasFailed {
            startsWhenReady = true
            var failure: Error?
            if case .stream(let decoder, _) = voice.item.source.content { failure = decoder.failure }
            recover(from: failure ?? PlaybackError.unreadableSource)
        } else {
            // The network is too slow. Playback goes on by itself when enough has arrived.
            start()
        }
    }
}
