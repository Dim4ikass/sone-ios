import UIKit

/// The radio and the tracks share the audio session, the lock screen and the colors, but only one of them sounds. The
/// driving mode continues whichever was on last.
extension AppContainer {
    func connectRadio() {
        radio.activate = { [audio] in try audio.session.activate() }
        // The queue stays where it is.
        radio.onWillPlay = { [audio] in audio.pause() }
        audio.onWillPlay = { [weak radio] in radio?.stop() }
        audio.onSessionEvent = { [weak self] event in
            self?.radio.handle(event)
            self?.car.outputDidChange()
            self?.headphones.handle(event)
        }
        radio.onChange = { [weak self] in self?.showRadio() }
        audio.nowPlaying.onBroadcastCommand = { [weak audio, weak radio] command in
            guard let radio else { return }
            switch command {
            case .play: radio.resume()
            case .pause: radio.pause()
            case .stop:
                radio.stop()
                audio?.stop(keepingQueue: true)
            case .togglePlayPause: radio.togglePlayPause()
            case .next, .previous, .seek, .setRepeat, .setShuffle: break
            }
        }
    }

    func connectCar() {
        car.currentDevice = { [audio] in audio.session.bluetoothDevice }
        car.onOpen = { [router] in
            // A sheet would lie on top of the driving mode, and the ones of the player close with it.
            router.quickAdd = nil
            router.isPlayerPresented = false
        }
        car.onResume = { [audio, radio] in
            if radio.station != nil { radio.resume() } else if audio.currentTrack != nil { audio.resume() }
        }
    }

    /// Lock screen and colors follow the station. Call after a language change too.
    func showRadio() {
        guard let station = radio.station else {
            guard isRadioShown else { return }
            isRadioShown = false
            audio.nowPlaying.endBroadcast()
            audio.updateNowPlaying()
            show(audio.currentTrack)
            return
        }
        isRadioShown = true
        audio.nowPlaying.update(NowPlayingController.Broadcast(
            title: station.name,
            subtitle: "\(localization[.radioLive]) · \(localization[.radio])",
            artwork: radio.artwork ?? PlaceholderArtwork.image(for: station),
            isPlaying: radio.state == .playing
        ))
        if let artwork = radio.artwork {
            let key = "radio \(station.id)"
            theme.awaitCover(key: key)
            theme.updateCover(artwork, key: key)
        } else {
            theme.clearCover()
        }
    }
}
