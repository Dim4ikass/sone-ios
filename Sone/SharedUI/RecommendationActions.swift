import Foundation

/// Connects recommendation actions (radio launch and dislike with undo) to playback and toast feedback.
extension RecommendationStore {
    /// Stores the dislike, immediately removes matching tracks from the queue and active suggestions, and shows an undo toast.
    func hide(
        _ track: Track,
        blockArtist: Bool,
        from audio: AudioEngineManager?,
        skips: Bool,
        toasts: ToastCenter? = nil,
        localization: LocalizationManager? = nil
    ) async {
        let restoreSuggested = dropSuggested(track, blockArtist: blockArtist)
        let isRecommendationQueue = audio?.queue.isMix == true || audio?.radioSource != nil
        let originalTrack = audio?.currentTrack?.id

        guard let inserted = await dislike(track, blockArtist: blockArtist) else {
            restoreSuggested()
            if let toasts, let localization {
                toasts.show(localization[.libraryFailure], symbolName: "exclamationmark.circle.fill")
            }
            return
        }

        if let audio, audio.currentTrack?.id == originalTrack,
           isRecommendationQueue == (audio.queue.isMix || audio.radioSource != nil) {
            if isRecommendationQueue {
                for item in audio.queue.list where item.id != audio.currentTrack?.id && isDisliked(item) {
                    audio.removeFromQueue(item)
                }
            } else if audio.currentTrack?.id != track.id {
                audio.removeFromQueue(track)
            }

            if let current = audio.currentTrack, (isRecommendationQueue || skips), isDisliked(current) {
                if audio.queue.list.count > 1, audio.canSkipForward {
                    audio.skipForward()
                    audio.removeFromQueue(current)
                } else if audio.radioSource != nil {
                    if !audio.waitForSimilar() { audio.pause() }
                } else {
                    audio.pause()
                }
            }
        }

        guard let toasts, let localization else { return }
        let artistName = track.artist.flatMap(Credits.primary) ?? localization.artist(of: track)
        let text = blockArtist
            ? String(format: localization[.toastArtistHidden], artistName)
            : localization[.toastHidden]
        let undoAction = ToastCenter.Action(title: localization[.undo]) { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                let undone = await self.undoDislikes(inserted)
                if undone {
                    restoreSuggested()
                } else {
                    toasts.show(localization[.libraryFailure], symbolName: "exclamationmark.circle.fill")
                }
            }
        }
        toasts.show(text, symbolName: "minus.circle.fill", action: undoAction)
    }

    /// Starts a continuous radio stream seeded by a track.
    func startTrackRadio(
        _ track: Track,
        audio: AudioEngineManager,
        toasts: ToastCenter,
        localization: LocalizationManager
    ) async {
        radioRequestID += 1
        let request = radioRequestID
        do {
            let similar = try await RadioService.trackRadio(track: track, exclude: [track.id], limit: 20)
            guard request == radioRequestID else { return }
            let tracks = [track] + similar.filter { $0.id != track.id }
            guard !similar.isEmpty else {
                toasts.show(localization[.trackRadioEmpty], symbolName: "dot.radiowaves.left.and.right")
                return
            }
            let title = localization.title(of: track)
            audio.playRadio(tracks, source: .track(id: track.id, title: title, artist: track.artist))
            toasts.show(
                String(format: localization[.trackRadioStarted], title),
                symbolName: "dot.radiowaves.left.and.right"
            )
        } catch {
            guard request == radioRequestID else { return }
            toasts.show(localization[.trackRadioError], symbolName: "exclamationmark.circle.fill")
        }
    }

    func rate(_ track: Track, more: Bool, toasts: ToastCenter, localization: LocalizationManager) {
        let undo = TasteFeedback.rate(artist: track.artist ?? "", title: track.title, more: more)
        let reverse = ToastCenter.Action(title: localization[.undo]) { [weak self] in
            if undo() { Task { @MainActor in await self?.refresh(force: true) } }
        }
        toasts.show(localization[more ? .tasteMore : .tasteLess],
                    symbolName: more ? "hand.thumbsup" : "hand.thumbsdown", action: reverse)
        Task { await refresh(force: true) }
    }

    /// Starts a continuous radio stream seeded by an artist.
    func startArtistRadio(
        name: String,
        deezerID: Int64?,
        audio: AudioEngineManager,
        toasts: ToastCenter,
        localization: LocalizationManager
    ) async {
        radioRequestID += 1
        let request = radioRequestID
        do {
            let tracks = try await RadioService.artistRadio(name: name, deezerID: deezerID, exclude: [], limit: 20)
            guard request == radioRequestID else { return }
            guard !tracks.isEmpty else {
                toasts.show(localization[.artistRadioEmpty], symbolName: "dot.radiowaves.left.and.right")
                return
            }
            audio.playRadio(tracks, source: .artist(name: name, deezerID: deezerID))
            toasts.show(
                String(format: localization[.artistRadioStarted], name),
                symbolName: "dot.radiowaves.left.and.right"
            )
        } catch {
            guard request == radioRequestID else { return }
            toasts.show(localization[.artistRadioError], symbolName: "exclamationmark.circle.fill")
        }
    }
}
