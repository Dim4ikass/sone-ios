import Foundation

struct LibraryItem: Identifiable {
    let id: String
    let title: String
    let artist: String
    let playable: Track?
}

struct PlaylistEntry {
    let trackID: String
    let position: Int64
    let addedAt: Int64
}

struct LibraryPlaylist: Identifiable {
    let id: String
    let title: String
    var entries: [PlaylistEntry]
}

struct LibrarySnapshot {
    var items: [String: LibraryItem] = [:]
    var tracks: [Track] = []
    var favorites: [String] = []
    var playlists: [LibraryPlaylist] = []
}

extension LibraryDatabase {
    func snapshot() throws -> LibrarySnapshot {
        let db = try open()
        var result = LibrarySnapshot()
        let rows = try db.rows("""
        SELECT t.id,t.title,t.artist,t.duration_sec,t.file_path,t.cover_path,
          EXISTS(SELECT 1 FROM folder_tracks f JOIN library_folders l ON l.id=f.folder_id
            WHERE l.path='ios:Documents' AND f.track_id=t.id) AS present
        FROM tracks t ORDER BY t.added_at DESC,t.id DESC
        """)
        for row in rows {
            guard let id = row["id"], let title = row["title"] else { throw LibraryFailure.invalid }
            let artist = row["artist"] ?? ""
            var playable: Track?
            if row["present"] == "1", let path = row["file_path"], let url = LocalLibraryScanner.url(path),
               let duration = Double(row["duration_sec"] ?? ""), duration.isFinite, duration > 0 {
                let track = Track(id: id, source: .file(url), title: title, artist: artist.isEmpty ? nil : artist,
                                  duration: duration, coverName: row["cover_path"])
                playable = track
                result.tracks.append(track)
            }
            result.items[id] = LibraryItem(id: id, title: title, artist: artist, playable: playable)
        }
        result.favorites = try db.rows("SELECT track_id FROM favorites ORDER BY added_at DESC,rowid DESC")
            .compactMap { $0["track_id"] }
        var entries: [String: [PlaylistEntry]] = [:]
        for row in try db.rows("SELECT playlist_id,track_id,position,added_at FROM playlist_tracks ORDER BY playlist_id,position") {
            guard let list = row["playlist_id"], let track = row["track_id"],
                  let position = Int64(row["position"] ?? ""), let added = Int64(row["added_at"] ?? "") else {
                throw LibraryFailure.invalid
            }
            entries[list, default: []].append(PlaylistEntry(trackID: track, position: position, addedAt: added))
        }
        for row in try db.rows("SELECT id,title FROM playlists ORDER BY title COLLATE NOCASE") {
            guard let id = row["id"], let name = row["title"] else { throw LibraryFailure.invalid }
            result.playlists.append(LibraryPlaylist(id: id, title: name, entries: entries[id] ?? []))
        }
        return result
    }

    func toggleFavorite(_ id: String) throws -> [String] {
        let db = try open()
        return try db.transaction {
            if try db.rows("SELECT 1 FROM favorites WHERE track_id=?", [id]).isEmpty {
                try db.rows("""
                INSERT INTO favorites(track_id,added_at)
                SELECT ?,max(CAST(unixepoch('subsec')*1000 AS INTEGER),coalesce(max(added_at)+1,0)) FROM favorites
                """, [id])
            } else {
                try db.rows("DELETE FROM favorites WHERE track_id=?", [id])
            }
            return try db.rows("SELECT track_id FROM favorites ORDER BY added_at DESC,rowid DESC").compactMap { $0["track_id"] }
        }
    }

    func savedTracks() throws -> [SQLRow] {
        try open().rows("SELECT * FROM tracks WHERE source!='local' AND preview=0 ORDER BY added_at DESC")
    }

    func savedCollections() throws -> [SQLRow] {
        try open().rows("SELECT kind,id FROM saved ORDER BY rowid DESC")
    }

    func subscriptions() throws -> [SQLRow] {
        try open().rows("SELECT * FROM artist_subscriptions ORDER BY subscribed_at DESC")
    }

    func dislikes() throws -> [SQLRow] {
        try open().rows("SELECT * FROM disliked_recommendations ORDER BY created_at DESC")
    }

    func history() throws -> [SQLRow] {
        try open().rows("SELECT * FROM play_history ORDER BY started_at DESC,id DESC")
    }

    /// Every listening session is one row. Its time grows while the track plays on.
    func record(_ session: ListeningSession) throws {
        guard session.seconds.isFinite, session.seconds > 0 else { return }
        let seconds = String(session.seconds)
        let started = String(Int64(session.startedAt.timeIntervalSince1970))
        let db = try open()
        let known = try db.rows("""
        UPDATE play_history SET listened_sec=max(listened_sec,CAST(? AS REAL)) WHERE track_id=? AND started_at=? RETURNING id
        """, [seconds, session.track.id, started])
        guard known.isEmpty else { return }
        try db.rows("""
        INSERT INTO play_history(track_id,started_at,listened_sec,source_playlist_id)
        SELECT id,?,?,(SELECT id FROM playlists WHERE id=?) FROM tracks WHERE id=?
        """, [started, seconds, session.track.playlistID, session.track.id])
    }

    /// What smart shuffle needs to know, in the order of `ids`.
    func playStatistics(_ ids: [String]) throws -> [(plays: Int, lastPlayed: Int64?, artist: String)] {
        let json = String(decoding: try JSONEncoder().encode(ids), as: UTF8.self)
        let rows = try open().rows("""
        SELECT t.artist,
          (SELECT count(*) FROM play_history h WHERE h.track_id=t.id) AS plays,
          (SELECT max(started_at) FROM play_history h WHERE h.track_id=t.id) AS last_played
        FROM json_each(?) j LEFT JOIN tracks t ON t.id=j.value ORDER BY j.key
        """, [json])
        guard rows.count == ids.count else { throw LibraryFailure.invalid }
        return rows.map { row in
            (Int(row["plays"] ?? "") ?? 0, Int64(row["last_played"] ?? ""), row["artist"] ?? "")
        }
    }

    /// Nil until the track has been measured.
    func loudness(of id: String) throws -> Double? {
        try open().rows("SELECT loudness_gain_db FROM tracks WHERE id=?", [id]).first?["loudness_gain_db"].flatMap(Double.init)
    }

    func saveLoudness(_ gain: Double, of id: String) throws {
        try open().rows("UPDATE tracks SET loudness_gain_db=? WHERE id=?", [String(gain), id])
    }

    /// Bytes on disk that downloaded audio may use.
    func cacheLimit() throws -> Int64 {
        let row = try open().rows("SELECT value FROM settings WHERE key='cache_limit_bytes'").first
        guard let limit = Int64(row?["value"] ?? ""), limit >= 0 else { throw LibraryFailure.invalid }
        return limit
    }

    // MARK: - Sound

    func soundSettings() throws -> (EqualizerSettings, PlaybackEnhancements) {
        let db = try open()
        let values = try settings(db, matching: "*")
        let range = PlaybackEnhancements.crossfadeRange
        let enhancements = PlaybackEnhancements(
            normalization: values["normalization_enabled"] == "1",
            crossfade: Double(values["crossfade_secs"] ?? "").map { $0.clamped(to: range) } ?? 0,
            gapless: values["gapless_enabled"] != "0"
        )
        return (try readEQ(db), enhancements)
    }

    func saveSound(_ equalizer: EqualizerSettings, _ enhancements: PlaybackEnhancements) throws {
        let json = String(decoding: try JSONEncoder().encode(equalizer.custom.bands), as: UTF8.self)
        let values = [
            "eq_enabled": equalizer.isEnabled ? "1" : "0",
            "eq_preset": equalizer.preset.rawValue,
            "eq_preamp_db": String(equalizer.custom.preamp),
            "eq_bands_json": json,
            "normalization_enabled": enhancements.normalization ? "1" : "0",
            "crossfade_secs": String(enhancements.crossfade),
            "gapless_enabled": enhancements.gapless ? "1" : "0"
        ]
        let db = try open()
        try db.transaction {
            for (key, value) in values {
                try db.rows("INSERT OR REPLACE INTO settings(key,value) VALUES(?,?)", [key, value])
            }
        }
    }

    /// Throws for values that the Windows version would not have written. The import relies on that.
    func readEQ(_ db: SQLite) throws -> EqualizerSettings {
        let values = try settings(db, matching: "eq_*")
        guard let preset = EqualizerPreset(rawValue: values["eq_preset"] ?? ""), let json = values["eq_bands_json"],
              let preamp = Double(values["eq_preamp_db"] ?? ""), EqualizerCurve.preampRange.contains(preamp),
              let enabled = values["eq_enabled"], ["0", "1"].contains(enabled) else { throw LibraryFailure.invalid }
        let bands = try JSONDecoder().decode([Double].self, from: Data(json.utf8))
        guard bands.count == EqualizerCurve.frequencies.count,
              bands.allSatisfy(EqualizerCurve.bandRange.contains) else { throw LibraryFailure.invalid }
        return EqualizerSettings(
            isEnabled: enabled == "1",
            preset: preset,
            custom: EqualizerCurve(preamp: preamp, bands: bands)
        )
    }

    private func settings(_ db: SQLite, matching pattern: String) throws -> [String: String] {
        var values: [String: String] = [:]
        for row in try db.rows("SELECT key,value FROM settings WHERE key GLOB ?", [pattern]) {
            if let key = row["key"] { values[key] = row["value"] }
        }
        return values
    }
}
