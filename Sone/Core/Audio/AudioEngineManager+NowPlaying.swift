import Foundation
import UIKit

/// Lock screen, play history and the events of the system.
extension AudioEngineManager {
    // MARK: - Lock screen

    /// Visible covers can recover after the initial lock screen request failed.
    func acceptArtwork(_ image: UIImage, for track: Track) {
        guard !stoppedBySystem, !nowPlaying.isBroadcast, track.id == currentTrack?.id,
              let key = track.coverKey, key == currentTrack?.coverKey,
              playingArtwork.upgrade(image, for: key) else { return }
        updateNowPlaying()
    }

    /// Call after a language change.
    func updateNowPlaying() {
        guard !stoppedBySystem, let track = currentTrack, let presentation = presentation?(track) else { return }
        nowPlaying.update(
            NowPlayingController.Item(
                id: track.id,
                presentation: presentation,
                duration: duration,
                elapsed: currentTime,
                rate: state == .playing ? speed.rate : 0,
                speed: speed.rate,
                canSkipForward: canSkipForward,
                shuffle: queue.shuffle,
                repeatMode: queue.repeatMode
            )
        )
    }

    // MARK: - Play history

    func beginListening() {
        guard let track = currentTrack else { return }
        if listening == nil { listening = ListeningSession(track: track, startedAt: Date()) }
        if audibleSince == nil { audibleSince = ProcessInfo.processInfo.systemUptime }
    }

    func saveListening() {
        guard let since = audibleSince, var session = listening else { return }
        session.seconds += ProcessInfo.processInfo.systemUptime - since
        audibleSince = nil
        listening = session
        onListen?(session)
    }

    /// iOS may end the app at any time, so a long track is not saved only when it is over.
    func saveListeningRegularly() {
        guard let since = audibleSince, ProcessInfo.processInfo.systemUptime - since > 30 else { return }
        saveListening()
        beginListening()
    }

    func reportProgress() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastProgress > 10 else { return }
        lastProgress = now
        onProgress?()
    }

    func endListening() {
        saveListening()
        listening = nil
    }

    func stop(keepingQueue: Bool = false) {
        let position = currentTime
        stoppedBySystem = true
        skipTask?.cancel()
        skipTask = nil
        loadTask?.cancel()
        measureTask?.cancel()
        stopPrefetch()
        preparationInterrupted = false
        startsWhenReady = false
        shuffleTask?.cancel()
        endListening()
        haltVoices()
        disarm()
        stopAutoplay()
        radioSource = nil
        graph.stop()
        loaded = nil
        if keepingQueue, let track = currentTrack {
            sourceInfo = SourceInfo(expecting: track)
            basePosition = position
            state = .paused
        } else {
            sourceInfo = SourceInfo()
            currentTrack = nil
            queue.clear()
            basePosition = 0
            state = .idle
        }
        playingArtwork.release()
        nowPlaying.clear()
        if !nowPlaying.isBroadcast { session.deactivate() }
    }

    // MARK: - System events

    func handle(_ event: AudioSessionController.Event) {
        switch event {
        case .interruptionBegan:
            if state == .playing {
                suspend(as: .interrupted)
            } else if state == .paused {
                haltVoices()
            } else if state == .preparing, startsWhenReady {
                preparationInterrupted = true
                startsWhenReady = false
            } else if state == .failed(.session) {
                // The hardware change of an incoming call can arrive before the interruption itself.
                state = .interrupted
            }

        case .interruptionEnded(let shouldResume):
            let interruptedLoad = preparationInterrupted && (state == .preparing || state == .paused)
            preparationInterrupted = false
            guard interruptedLoad || state == .interrupted || state == .failed(.session) else { return }
            if shouldResume { resume() } else { pause() }

        case .outputLost:
            pause()
            haltVoices()
            outputInfo = session.outputInfo

        case .outputChanged:
            outputInfo = session.outputInfo

        case .engineConfigurationChanged:
            guard !graph.isRunning else { return }
            let continues = state == .playing && !session.hasJustLostExternalOutput
            if continues {
                basePosition = currentTime
            } else if state == .playing {
                pause()
            }
            haltVoices()
            graph.rebuild()
            if continues { start() }
            outputInfo = session.outputInfo

        case .servicesReset:
            pause()
            haltVoices()
            graph.rebuild()
            // Sources hold references into the old audio server.
            if !stoppedBySystem, state == .paused, let track = currentTrack {
                load(track, at: basePosition, starts: false)
            }
        }
    }

    func handle(_ command: NowPlayingController.Command) {
        switch command {
        case .play: resume()
        case .pause: pause()
        case .stop: stop(keepingQueue: true)
        case .togglePlayPause: togglePlayPause()
        case .next: skipForward()
        case .previous: skipBack()
        case .seek(let time): seek(to: time)
        case .setRepeat(let mode): setRepeat(mode)
        case .setShuffle(let isOn):
            // The system knows only on and off. A smart order that already runs stays.
            if isOn != (queue.shuffle != .off) { setShuffle(isOn ? .normal : .off) }
        }
    }
}
