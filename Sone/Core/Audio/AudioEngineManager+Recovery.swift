import Foundation

/// What happens when a track cannot be opened or breaks off: another upload, then the next track, then a message.
extension AudioEngineManager {
    /// The audio engine keeps running meanwhile. Without it iOS would stop the app in the background.
    func recover(from error: Error) {
        guard let track = currentTrack else { return }
        // The next attempt has to open the track again.
        loaded = nil
        if track.site != nil, startsWhenReady,
           let delay = LinkRepair.reconnectDelay(after: error, attempt: networkAttempt) {
            networkAttempt += 1
            state = .preparing
            updateNowPlaying()
            // A new selection cancels loadTask. Read the latest seek and pause state after the wait.
            loadTask = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
                guard !Task.isCancelled, let self, currentTrack?.id == track.id, state == .preparing else { return }
                guard startsWhenReady else {
                    state = .paused
                    updateNowPlaying()
                    return
                }
                networkResumeAt = basePosition
                load(track, at: basePosition, reconnecting: true)
            }
            return
        }
        guard track.site != nil, LinkRepair.isBroken(error), let repair else { return giveUp(track, error) }
        state = .preparing
        updateNowPlaying()
        loadTask = Task { [weak self] in
            let isRepaired = await repair(track, error)
            guard !Task.isCancelled, let self else { return }
            if isRepaired {
                load(track, at: basePosition, starts: startsWhenReady)
            } else {
                giveUp(track, error)
            }
        }
    }

    /// Goes on with the queue, unless the reason concerns all tracks or too many in a row were broken.
    private func giveUp(_ track: Track, _ error: Error) {
        guard LinkRepair.isBroken(error), startsWhenReady, !stopsAfterTrack, let place = queue.skipTarget,
              queue[place].id != track.id, limits.maySkip() else { return fail(PlaybackError(error), because: error) }
        DiagnosticLog.shared.add(.error, .player, "\(track.storedKey ?? "file"): \(DiagnosticLog.describe(error)), skipped")
        onSkipBroken?(track)
        queue.move(to: place)
        loadCurrent()
    }
}
