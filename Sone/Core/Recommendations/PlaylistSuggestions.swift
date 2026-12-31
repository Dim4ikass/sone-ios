import Foundation

/// Suggests tracks that fit a specific playlist, excluding existing playlist items and hidden recommendations.
enum PlaylistSuggestions {
    /// Returns up to `limit` suggested tracks, using Deezer when online and playable library tracks as fallback.
    static func load(for playlistID: String, limit: Int = 16, exclude: [Track.ID] = []) async throws -> [Track] {
        let clamped = min(max(limit, 1), 50)
        let db = LibraryDatabase.shared
        let initial = try await db.playlistTaste(for: playlistID)

        var onlineError: Error?
        var picks: MixPicks?
        if !initial.profile.artists.isEmpty {
            do {
                let calendar = try await db.calendar()
                picks = try await MixPicks.load(for: initial.profile, top: true, fresh: false, calendar: calendar)
            } catch {
                onlineError = error
            }
        }

        let tracks = try await db.finishPlaylistSuggestions(
            for: playlistID,
            picks: picks,
            exclude: exclude,
            limit: clamped
        )
        if tracks.isEmpty, let onlineError { throw onlineError }
        return tracks
    }
}

extension LibraryDatabase {
    struct PlaylistTaste {
        let profile: MixProfile
        let memberIDs: Set<String>
    }

    /// Taste profile derived from one playlist's tracks, falling back to general taste when the playlist is empty.
    func playlistTaste(for playlistID: String) throws -> PlaylistTaste {
        let db = try open()
        return try playlistTaste(for: playlistID, in: db)
    }

    private func playlistTaste(for playlistID: String, in db: SQLite) throws -> PlaylistTaste {
        let general = try mixProfile(cached: [])
        let rows = try db.rows("""
        SELECT t.id,t.artist,t.title FROM playlist_tracks p JOIN tracks t ON t.id=p.track_id WHERE p.playlist_id=?
        """, [playlistID])
        let memberIDs = Set(rows.compactMap { $0["id"] })
        guard !rows.isEmpty else { return PlaylistTaste(profile: general, memberIDs: memberIDs) }

        let hidden = try hiddenMusic()
        var profile = MixProfile()
        profile.known = general.known
        profile.hidden = hidden
        profile.excluded = hidden.artists

        var counts: [String: Int] = [:]
        for row in rows {
            let artist = row["artist"] ?? ""
            let title = row["title"] ?? ""
            profile.blocked.insert(MixText.key(artist, title))
            profile.blockedEditions.insert(MixIdentity.key(artist, title))
            guard !hidden.covers(artist: artist, title: title) else { continue }
            for name in MixText.artistKeys(artist) { counts[name, default: 0] += 1 }
        }
        profile.artists = counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
        return PlaylistTaste(profile: profile, memberIDs: memberIDs)
    }

    func finishPlaylistSuggestions(
        for playlistID: String,
        picks: MixPicks?,
        exclude: [Track.ID],
        limit: Int
    ) throws -> [Track] {
        let db = try open()
        let ids: [String] = try db.transaction {
            // Re-read the playlist and dislikes inside the transaction so concurrent edits always win.
            let taste = try playlistTaste(for: playlistID, in: db)
            let profile = taste.profile
            let excludeSet = Set(exclude)
            let excludeKeys = try songKeys(of: exclude, in: db)

            var result: [String] = []
            var seenIDs = taste.memberIDs

            if let picks {
                let poolLimit = min(120, max(40, limit * 4))
                let pool = picks.select(.daily, for: profile, limit: poolLimit)
                var fresh: [DeezerSong] = []
                var repeated: [DeezerSong] = []
                for song in pool {
                    if excludeKeys.contains(MixIdentity.key(song.artist, song.title)) {
                        repeated.append(song)
                    } else {
                        fresh.append(song)
                    }
                }
                if !exclude.isEmpty, fresh.count > 1 { fresh.shuffle() }

                var deferred: [String] = []
                for song in fresh + repeated {
                    guard result.count < limit else { break }
                    guard let id = try save(song, profile: profile, in: db), !taste.memberIDs.contains(id) else { continue }
                    if excludeSet.contains(id) {
                        if !deferred.contains(id) { deferred.append(id) }
                    } else if seenIDs.insert(id).inserted {
                        result.append(id)
                    }
                }
                for id in deferred {
                    guard result.count < limit else { break }
                    if seenIDs.insert(id).inserted { result.append(id) }
                }
            }

            if result.count < limit {
                try appendLocalSuggestions(
                    profile: profile,
                    exclude: excludeSet,
                    seenIDs: &seenIDs,
                    result: &result,
                    limit: limit,
                    in: db
                )
            }
            return result
        }
        return try tracks(ids)
    }

    private func appendLocalSuggestions(
        profile: MixProfile,
        exclude: Set<String>,
        seenIDs: inout Set<String>,
        result: inout [String],
        limit: Int,
        in db: SQLite
    ) throws {
        let wanted = Set(profile.artists)
        var seenKeys = try songKeys(of: result, in: db)
        var freshMatch: [String] = []
        var freshOther: [String] = []
        var repeatMatch: [String] = []
        var repeatOther: [String] = []

        let rows = try db.rows("""
        SELECT \(Self.trackColumns) FROM tracks t WHERE t.preview=0 ORDER BY random() LIMIT 300
        """)
        for row in rows {
            guard let track = Self.track(row) else { continue }
            let artist = track.artist ?? ""
            guard !seenIDs.contains(track.id), profile.allows(artist: artist, title: track.title) else { continue }
            guard seenKeys.insert(MixIdentity.key(artist, track.title)).inserted else { continue }
            let isMatch = MixText.artistKeys(artist).contains(where: wanted.contains)
            let isExcluded = exclude.contains(track.id)
            switch (isExcluded, isMatch) {
            case (false, true): freshMatch.append(track.id)
            case (false, false): freshOther.append(track.id)
            case (true, true): repeatMatch.append(track.id)
            case (true, false): repeatOther.append(track.id)
            }
        }
        for id in freshMatch + freshOther + repeatMatch + repeatOther {
            guard result.count < limit else { break }
            if seenIDs.insert(id).inserted { result.append(id) }
        }
    }
}
