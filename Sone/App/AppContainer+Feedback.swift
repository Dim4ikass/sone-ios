import Combine
import Foundation

extension AppContainer {
    // AudioPlaybackIntent executes in the app process, even with no scene on screen.
    static weak var playingApp: AppContainer?

    func connectFeedback() {
        Self.playingApp = self
        let player = audio.nowPlaying
        player.onFeedbackRefresh = { [weak self] in self?.refreshFeedback() }
        player.onFeedback = { [weak self] action, enabled in
            await self?.applyFeedback(action, enabled: enabled)
        }
        library.$data.compactMap { $0.favorites }.removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshFeedback() }
            .store(in: &cancellables)
        recommendations.$dislikes.receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshFeedback() }
            .store(in: &cancellables)
    }

    private var feedbackTrack: Track? {
        guard let track = audio.currentTrack, audio.nowPlaying.trackID == track.id,
              !audio.nowPlaying.isBroadcast, !audio.stoppedBySystem else { return nil }
        return track
    }

    private func refreshFeedback() {
        guard let track = feedbackTrack else { return }
        let saved = library.data.favorites.contains(track.id)
        let hidden = recommendations.hiddenSong(track) != nil
        audio.nowPlaying.setFeedback(.favorite, active: saved, title: localization[saved ? .unlike : .like])
        audio.nowPlaying.setFeedback(.hide, active: hidden, title: localization[hidden ? .allowAgain : .dislike],
                                     enabled: hidden || !recommendations.isDisliked(track))
    }

    // A remote undo must never also unblock an artist. Requests from Control Center
    // are toggles, MediaPlayer supplies the desired state explicitly.
    @discardableResult
    func applyFeedback(_ action: NowPlayingController.Feedback, enabled: Bool? = nil) async -> Bool {
        guard let track = feedbackTrack, !feedbackInProgress else { return false }
        feedbackInProgress = true
        defer { feedbackInProgress = false; refreshFeedback() }
        switch action {
        case .favorite:
            let saved = library.data.favorites.contains(track.id)
            let desired = enabled ?? !saved
            if desired != saved { await library.toggle(track.id) }
            return library.data.favorites.contains(track.id) == desired
        case .hide:
            let entry = recommendations.hiddenSong(track)
            let desired = enabled ?? (entry == nil)
            if let entry, !desired {
                await recommendations.remove(entry)
            } else if desired && !recommendations.isDisliked(track) {
                await recommendations.hide(track, blockArtist: false, from: audio, skips: false,
                                           toasts: toasts, localization: localization)
            }
            return (recommendations.hiddenSong(track) != nil) == desired
        }
    }
}

extension RecommendationStore {
    func hiddenSong(_ track: Track) -> Dislike? {
        let key = MixIdentity.key(track.artist ?? "", track.title)
        return dislikes.first { !$0.isArtist && MixIdentity.key($0.artist, $0.title) == key }
    }
}
