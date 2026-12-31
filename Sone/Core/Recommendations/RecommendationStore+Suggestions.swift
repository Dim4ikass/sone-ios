import Foundation

/// Playlist suggestions and dislike undo state managed on `RecommendationStore`.
extension RecommendationStore {
    func reloadDislikes() async {
        try? await reloadHidden()
    }

    /// Reverts the entries that a single dislike action inserted.
    func undoDislikes(_ entries: [Dislike]) async -> Bool {
        guard !entries.isEmpty else { return true }
        do {
            try await db.removeDislikes(entries)
            try await reloadFilteredMixes()
            return true
        } catch {
            problem = .libraryFailure
            return false
        }
    }

    /// Loads or refreshes suggested tracks for a playlist. Passing `refresh: true` excludes the currently shown tracks.
    func loadSuggestions(for playlistID: String, refresh: Bool = false) async {
        if suggestedPlaylistID == playlistID {
            if isLoadingSuggestions { return }
            if !refresh, !suggestedTracks.isEmpty { return }
        }
        suggestionRequestID += 1
        let request = suggestionRequestID
        let exclude = (refresh && suggestedPlaylistID == playlistID)
            ? Array(suggestedTracks.prefix(12).map(\.id))
            : []
        let switching = suggestedPlaylistID != playlistID
        suggestedPlaylistID = playlistID
        isLoadingSuggestions = true
        suggestionsFailed = false
        if switching { suggestedTracks = [] }

        do {
            let found = try await PlaylistSuggestions.load(for: playlistID, limit: 16, exclude: exclude)
            guard request == suggestionRequestID else { return }
            suggestedTracks = found.filter { !isDisliked($0) }
            isLoadingSuggestions = false
        } catch {
            guard request == suggestionRequestID else { return }
            isLoadingSuggestions = false
            suggestionsFailed = true
        }
    }

    /// Immediately removes hidden tracks from the active playlist suggestion buffer and returns an undo callback.
    func dropSuggested(_ track: Track, blockArtist: Bool) -> @MainActor () -> Void {
        guard !suggestedTracks.isEmpty, let playlistID = suggestedPlaylistID else { return {} }
        let previous = suggestedTracks
        let artistKey = blockArtist ? track.artist.map(MixText.artistKey) : nil
        let remaining = previous.filter { candidate in
            if candidate.id == track.id { return false }
            if let artistKey, !artistKey.isEmpty,
               MixText.artistKeys(candidate.artist ?? "").contains(artistKey) {
                return false
            }
            return true
        }
        guard remaining.count < previous.count else { return {} }
        suggestedTracks = remaining
        return { [weak self] in
            guard let self, self.suggestedPlaylistID == playlistID else { return }
            self.suggestedTracks = previous
        }
    }
}
