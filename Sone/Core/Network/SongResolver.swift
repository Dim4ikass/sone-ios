import Foundation

/// Finds the audio of a track from the internet.
///
/// YouTube and SoundCloud have it themselves. For Deezer and Spotify the same recording is looked for on
/// these two sites. What was found is remembered, so the search happens once. `LinkRepairer` remembers a replacement for
/// a song of YouTube or SoundCloud in the same place.
enum SongResolver {
    private static let attempts = 3

    static func audio(for track: Track, quality: StreamQuality) async throws -> RemoteAudio {
        guard case .online(let song) = track.source else { throw OnlineFailure.unavailable }
        if AudioPlatform(song.site) != nil, let page = try? await LibraryDatabase.shared.replacementPage(of: track.id) {
            do {
                return try await audio(ofPage: page, quality: quality)
            } catch where LinkRepair.isBroken(error) {
                // The replacement is gone too. Perhaps the first upload is back.
            }
        }
        switch song.site {
        case .youtube: return try await YouTube.shared.audio(song.id, quality: quality)
        case .soundcloud: return try await SoundCloud.shared.audio(song.id, quality: quality)
        case .deezer, .spotify: return try await match(track, quality: quality)
        }
    }

    /// Who delivers the audio. For Deezer and Spotify this is known once the audio has been found.
    static func platform(of track: Track) async -> AudioPlatform? {
        guard let site = track.site else { return nil }
        let own = AudioPlatform(site)
        let library = LibraryDatabase.shared
        let resolved = own == nil ? try? await library.resolvedPage(of: track.id) : try? await library.replacementPage(of: track.id)
        guard let page = resolved, let host = URLComponents(string: page)?.host else { return own }
        return host.hasSuffix("soundcloud.com") ? .soundcloud : .youtube
    }

    private static func match(_ track: Track, quality: StreamQuality) async throws -> RemoteAudio {
        let library = LibraryDatabase.shared
        let artist = track.artist ?? ""
        var tried: Set<String> = []
        var failure: Error = OnlineFailure.noMatch

        /// Nil when this page does not have the song. Only a lost connection ends the search.
        func attempt(_ page: String, tolerance: TimeInterval = SongRanking.tolerance) async throws -> RemoteAudio? {
            guard tried.insert(page).inserted else { return nil }
            do {
                let audio = try await audio(ofPage: page, quality: quality)
                guard track.duration <= 0 || abs(audio.duration - track.duration) <= tolerance else {
                    return nil
                }
                try? await library.saveResolved(page, duration: audio.duration, of: track.id)
                return audio
            } catch let error as OnlineFailure {
                failure = error
                return nil
            }
        }

        if let page = try await library.resolvedPage(of: track.id),
           let audio = try await attempt(page, tolerance: LinkRepair.tolerance) {
            return audio
        }
        for site in [OnlineSite.youtube, .soundcloud] {
            if site == .soundcloud,
               let page = try await library.soundCloudPage(title: track.title, artist: artist, duration: track.duration),
               let audio = try await attempt(page) {
                return audio
            }
            let found: [OnlineTrack]
            do {
                found = try await OnlineSearch.tracks(SongText.query(artist, track.title), on: site)
            } catch let error as OnlineFailure {
                failure = error
                continue
            }
            let candidates = SongRanking.candidates(found, artist: artist, title: track.title, duration: track.duration)
            for candidate in candidates.prefix(attempts) {
                if let audio = try await attempt(candidate.page) { return audio }
            }
        }
        throw failure
    }

    static func audio(ofPage page: String, quality: StreamQuality) async throws -> RemoteAudio {
        guard let address = URLComponents(string: page) else { throw OnlineFailure.unavailable }
        switch address.host {
        case "www.youtube.com", "music.youtube.com", "youtube.com":
            guard let id = address.queryItems?.first(where: { $0.name == "v" })?.value else {
                throw OnlineFailure.unavailable
            }
            return try await YouTube.shared.audio(id, quality: quality)
        case "youtu.be":
            return try await YouTube.shared.audio(String(address.path.dropFirst()), quality: quality)
        default:
            return try await SoundCloud.shared.audio(page, quality: quality)
        }
    }
}
