import UIKit

/// The radio and the tracks share the audio session, the lock screen and the colors, but only one of them sounds.
extension AppContainer {
    func connectRadio() {
        radio.activate = { [audio] in try audio.session.activate() }
        // The queue stays where it is.
        radio.onWillPlay = { [audio] in audio.pause() }
        audio.onWillPlay = { [radio] in radio.stop() }
        audio.onSessionEvent = { [radio] event in radio.handle(event) }
        radio.onChange = { [weak self] in self?.showRadio() }
        audio.nowPlaying.onBroadcastCommand = { [radio] command in
            switch command {
            case .play: radio.resume()
            case .pause: radio.pause()
            case .togglePlayPause: radio.togglePlayPause()
            case .next, .previous, .seek, .setRepeat, .setShuffle: break
            }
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
        if let artwork = radio.artwork { theme.updateCover(artwork, key: "radio \(station.id)") } else { theme.clearCover() }
    }
}
