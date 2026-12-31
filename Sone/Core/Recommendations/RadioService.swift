import Foundation

/// Builds continuous track and artist radio streams from Deezer with a local library fallback when offline.
enum RadioService {
    private struct Picks {
        var seedArtist: [DeezerSong]
        var similar: [DeezerSong]
    }

    /// Generates tracks similar to `track` using Deezer artist radio/related/top and an offline library fallback.
    static func trackRadio(track: Track, exclude: [Track.ID] = [], limit: Int = 20) async throws -> [Track] {
        let clamped = min(max(limit, 1), 30)
        let db = LibraryDatabase.shared
        let profile = try await db.mixProfile(cached: [])
        let hidden = try await db.hiddenMusic()
        var blocked = Set(exclude)
        blocked.insert(track.id)

        let candidates: [DeezerSong]
        if let artistID = await resolveArtistID(for: track),
           let picks = try? await fetchForArtist(artistID, hiddenArtists: hidden.artists) {
            candidates = interleave(picks, seedRatio: 4)
        } else {
            candidates = []
        }

        return try await db.finishRadio(
            candidates: candidates,
            profile: profile,
            seedArtist: track.artist,
            blockedIDs: blocked,
            limit: clamped
        )
    }

    /// Generates tracks for an artist and similar artists, falling back to the local library when offline.
    static func artistRadio(
        name: String, deezerID: Int64?, exclude: [Track.ID] = [], limit: Int = 20
    ) async throws -> [Track] {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || deezerID != nil else { throw LibraryFailure.invalid }
        let clamped = min(max(limit, 1), 30)
        let db = LibraryDatabase.shared
        let profile = try await db.mixProfile(cached: [])
        let hidden = try await db.hiddenMusic()

        let candidates: [DeezerSong]
        if let artist = try? await Deezer.artist(trimmed, id: deezerID),
           let picks = try? await fetchForArtist(artist.id, hiddenArtists: hidden.artists) {
            candidates = interleave(picks, seedRatio: 3)
        } else {
            candidates = []
        }

        return try await db.finishRadio(
            candidates: candidates,
            profile: profile,
            seedArtist: trimmed,
            blockedIDs: Set(exclude),
            limit: clamped
        )
    }

    // MARK: - Deezer fetching

    private static func resolveArtistID(for track: Track) async -> Int64? {
        if case .online(let ref) = track.source, ref.site == .deezer, let id = Int64(ref.id),
           let found = try? await Deezer.trackArtistID(id) {
            return found
        }
        guard let artist = track.artist else { return nil }
        for part in artist.components(separatedBy: ", ") {
            let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if let found = try? await Deezer.artist(trimmed, id: nil) { return found.id }
        }
        return nil
    }

    private static func fetchForArtist(_ artistID: Int64, hiddenArtists: Set<String>) async throws -> Picks {
        async let topTask = Deezer.top(artistID, limit: 20)
        async let radioTask = Deezer.radio(artistID, limit: 40)
        async let relatedTask = Deezer.related(artistID, limit: 16)

        var seedArtist = try await topTask
        var radio = (try? await radioTask) ?? []
        let relatedArtists = (try? await relatedTask) ?? []

        var seenArtists: Set<Int64> = [artistID]
        var chosenRelated: [Int64] = []
        for artist in relatedArtists {
            let key = MixText.artistKey(artist.name)
            guard !hiddenArtists.contains(key), seenArtists.insert(artist.id).inserted else { continue }
            chosenRelated.append(artist.id)
            if chosenRelated.count >= 5 { break }
        }

        let fetched = (try? await chosenRelated.concurrentMap(limit: 4) { id -> [DeezerSong] in
            var songs = (try? await Deezer.top(id, limit: 8)) ?? []
            songs.shuffle()
            return songs
        }) ?? []
        var relatedSlices = fetched.filter { !$0.isEmpty }.map { $0[...] }
        var related: [DeezerSong] = []
        for _ in 0..<8 {
            let before = related.count
            for index in relatedSlices.indices {
                if let song = relatedSlices[index].popFirst() { related.append(song) }
            }
            if related.count == before { break }
        }

        seedArtist.shuffle()
        radio.shuffle()

        var similar: [DeezerSong] = []
        similar.reserveCapacity(radio.count + related.count)
        var radioSlice = radio[...]
        var relatedSlice = related[...]
        while !radioSlice.isEmpty || !relatedSlice.isEmpty {
            if let song = radioSlice.popFirst() { similar.append(song) }
            if let song = relatedSlice.popFirst() { similar.append(song) }
        }
        return Picks(seedArtist: seedArtist, similar: similar)
    }

    private static func interleave(_ picks: Picks, seedRatio: Int) -> [DeezerSong] {
        var out: [DeezerSong] = []
        out.reserveCapacity(picks.seedArtist.count + picks.similar.count)
        var own = picks.seedArtist[...]
        var sim = picks.similar[...]
        var step = 0
        while !own.isEmpty || !sim.isEmpty {
            let next: DeezerSong?
            if seedRatio > 0 && step % seedRatio == 0 {
                next = own.popFirst() ?? sim.popFirst()
            } else {
                next = sim.popFirst() ?? own.popFirst()
            }
            guard let song = next else { break }
            out.append(song)
            step += 1
        }
        return out
    }
}

extension LibraryDatabase {
    /// Filters candidates against dislikes and exclusions, persists preview tracks, and fills gaps from the local library.
    func finishRadio(
        candidates: [DeezerSong],
        profile: MixProfile,
        seedArtist: String?,
        blockedIDs: Set<String>,
        limit: Int
    ) throws -> [Track] {
        let db = try open()
        let ids: [String] = try db.transaction {
            // Reload dislikes inside the transaction so concurrent "Don't recommend" taps always win.
            let hidden = try hiddenMusic()
            var blocked = try songKeys(of: Array(blockedIDs), in: db)
            var result: [String] = []
            var seenIDs = blockedIDs

            for song in candidates {
                guard result.count < limit else { break }
                guard !hidden.covers(artist: song.artist, title: song.title) else { continue }
                let key = MixIdentity.key(song.artist, song.title)
                guard !blocked.contains(key) else { continue }
                if let id = try save(song, profile: profile, in: db), seenIDs.insert(id).inserted {
                    blocked.insert(key)
                    result.append(id)
                }
            }

            if result.count < limit {
                let needle = seedArtist.map(MixText.artistKey).flatMap { $0.isEmpty ? nil : $0 }
                var matching: [(id: String, key: MixText.SongKey)] = []
                var others: [(id: String, key: MixText.SongKey)] = []
                let rows = try db.rows("""
                SELECT \(Self.trackColumns) FROM tracks t WHERE t.preview=0 ORDER BY random() LIMIT 300
                """)
                for row in rows {
                    guard let track = Self.track(row) else { continue }
                    let artist = track.artist ?? ""
                    guard !seenIDs.contains(track.id), !hidden.covers(artist: artist, title: track.title) else { continue }
                    let key = MixIdentity.key(artist, track.title)
                    guard !blocked.contains(key) else { continue }
                    if let needle, MixText.artistKeys(artist).contains(needle) {
                        matching.append((track.id, key))
                    } else {
                        others.append((track.id, key))
                    }
                }
                for item in matching + others {
                    guard result.count < limit else { break }
                    if seenIDs.insert(item.id).inserted && blocked.insert(item.key).inserted {
                        result.append(item.id)
                    }
                }
            }
            return result
        }
        return try tracks(ids)
    }

    func songKeys(of ids: [String], in db: SQLite) throws -> Set<MixText.SongKey> {
        guard !ids.isEmpty else { return [] }
        let json = String(decoding: try JSONEncoder().encode(ids), as: UTF8.self)
        let rows = try db.rows("""
        SELECT t.artist,t.title FROM json_each(?) j JOIN tracks t ON t.id=CAST(j.value AS INTEGER)
        """, [json])
        return Set(rows.compactMap { row in
            guard let title = row["title"] else { return nil }
            return MixIdentity.key(row["artist"] ?? "", title)
        })
    }
}
