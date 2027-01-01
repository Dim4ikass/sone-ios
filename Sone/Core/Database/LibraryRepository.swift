import Foundation

struct LibraryItem: Identifiable, Equatable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let playable: Track?
}

struct PlaylistEntry: Equatable {
    let trackID: String
    let position: Int64
    let addedAt: Int64
}

struct LibraryPlaylist: Identifiable, Equatable {
    let id: String
    let title: String
    /// Written by the user. Empty without one.
    var note = ""
    /// Nil at the root.
    var folderID: String? = nil
    /// See `PlaylistCoverStore`.
    var customCover: String? = nil
    var entries: [PlaylistEntry]
}

struct LibrarySnapshot: Equatable {
    var items: [String: LibraryItem] = [:]
    var tracks: [Track] = []
    var favorites: [String] = []
    var likedAlbums: [String: LibraryAlbum] = [:]
    /// Songs from the internet that are on the device for good, newest first.
    var downloads: [String] = []
    var playlists: [LibraryPlaylist] = []
    var folders: [PlaylistFolder] = []
}

extension LibraryDatabase {
    func snapshot() throws -> LibrarySnapshot {
        let db = try open()
        var result = LibrarySnapshot()
        try db.forEachRow("""
        SELECT \(Self.trackColumns),t.album FROM tracks t
        WHERE t.preview=0 OR EXISTS(SELECT 1 FROM playlist_tracks p WHERE p.track_id=t.id)
          OR EXISTS(SELECT 1 FROM favorites f WHERE f.track_id=t.id)
        ORDER BY t.added_at DESC,t.id DESC
        """) { row in
            guard let id = row["id"], let title = row["title"] else { throw LibraryFailure.invalid }
            let artist = row["artist"] ?? ""
            let playable = Self.track(row)
            if let track = playable { result.tracks.append(track) }
            result.items[id] = LibraryItem(id: id, title: title, artist: artist, album: row["album"] ?? "", playable: playable)
        }
        result.favorites = try db.rows("SELECT track_id FROM favorites ORDER BY added_at DESC,rowid DESC")
            .compactMap { $0["track_id"] }
        result.downloads = try downloads()
        result.likedAlbums = try likedAlbums()
        var entries: [String: [PlaylistEntry]] = [:]
        try db.forEachRow("SELECT playlist_id,track_id,position,added_at FROM playlist_tracks ORDER BY playlist_id,position") { row in
            guard let list = row["playlist_id"], let track = row["track_id"],
                  let position = Int64(row["position"] ?? ""), let added = Int64(row["added_at"] ?? "") else {
                throw LibraryFailure.invalid
            }
            entries[list, default: []].append(PlaylistEntry(trackID: track, position: position, addedAt: added))
        }
        let notes = try playlistNotes()
        for row in try db.rows("SELECT id,title,folder_id,custom_cover_path FROM playlists ORDER BY title COLLATE NOCASE") {
            guard let id = row["id"], let name = row["title"] else { throw LibraryFailure.invalid }
            result.playlists.append(LibraryPlaylist(
                id: id, title: name, note: notes[id] ?? "", folderID: row["folder_id"],
                customCover: row["custom_cover_path"], entries: entries[id] ?? []
            ))
        }
        result.folders = try folders()
        return result
    }

    func toggleFavorite(_ id: String) throws -> [String] {
        try editFavorite(id).ids
    }

    func editFavorite(_ id: String) throws -> (ids: [String], removed: LibraryRemoval?) {
        let db = try open()
        return try db.transaction {
            let removed = try db.rows("""
            DELETE FROM favorites WHERE track_id=? RETURNING track_id,added_at,
                (SELECT json_array(source,external_id,file_path) FROM tracks WHERE id=track_id) AS identity_key
            """, [id])
            if removed.isEmpty {
                try db.rows("UPDATE tracks SET preview=0 WHERE id=? AND preview=1", [id])
                try db.rows("""
                INSERT INTO favorites(track_id,added_at)
                SELECT ?,max(CAST(unixepoch('subsec')*1000 AS INTEGER),coalesce(max(added_at)+1,0)) FROM favorites
                """, [id])
            }
            let ids = try db.rows("SELECT track_id FROM favorites ORDER BY added_at DESC,rowid DESC").compactMap { $0["track_id"] }
            return (ids, removed.isEmpty ? nil : LibraryRemoval(playlist: nil, rows: removed))
        }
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
        // Whatever was played belongs to the library, and to the taste that the mixes follow.
        try db.rows("UPDATE tracks SET preview=0 WHERE id=? AND preview=1", [session.track.id])
        try db.rows("""
        INSERT INTO play_history(track_id,started_at,listened_sec,source_playlist_id)
        SELECT id,?,?,(SELECT id FROM playlists WHERE id=?) FROM tracks WHERE id=?
        """, [started, seconds, session.track.playlistID, session.track.id])
    }

    /// What smart shuffle needs to know, in the order of `ids`.
    func playStatistics(_ ids: [String]) throws -> [(plays: Int, lastPlayed: Int64?, artist: String)] {
        guard !ids.isEmpty else { return [] }
        try Task.checkCancellation()
        let json = String(decoding: try JSONEncoder().encode(ids), as: UTF8.self)
        // Read each requested history once, including when a queue repeats a track.
        var stats: [String: (Int, Int64?, String)] = [:]
        try open().forEachRow("""
        SELECT t.id, t.artist, count(h.track_id) AS plays, max(h.started_at) AS last_played
        FROM tracks t LEFT JOIN play_history h ON h.track_id=t.id
        WHERE t.id IN (SELECT value FROM json_each(?))
        GROUP BY t.id
        """, [json]) { row in
            try Task.checkCancellation()
            guard let id = row["id"] else { throw LibraryFailure.invalid }
            stats[id] = (Int(row["plays"] ?? "") ?? 0, Int64(row["last_played"] ?? ""), row["artist"] ?? "")
        }
        return ids.map { stats[$0] ?? (0, nil, "") }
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

    func saveCacheLimit(_ bytes: Int64) throws {
        guard bytes >= 32 * 1024 * 1024 else { throw LibraryFailure.invalid }
        try open().rows("INSERT OR REPLACE INTO settings(key,value) VALUES('cache_limit_bytes',?)", [String(bytes)])
    }

    // MARK: - Sound

    /// Only this app has the key, it does not travel with a backup.
    static let loudnessKey = "loudness_target"

    func soundSettings() throws -> (EqualizerSettings, PlaybackEnhancements) {
        let db = try open()
        try adoptLoudnessTarget(db)
        let values = try Self.settings(db, matching: "*")
        let enhancements = PlaybackEnhancements(
            normalization: values["normalization_enabled"] == "1",
            crossfade: PlaybackEnhancements.crossfade(Double(values["crossfade_secs"] ?? "") ?? 0),
            gapless: values["gapless_enabled"] != "0"
        )
        return (try Self.readEQ(db), enhancements)
    }

    /// Gains for another target level would make the tracks unequal. A library that has never seen this level also gets
    /// the normalization switched on, once. From then on the switch belongs to the user.
    private func adoptLoudnessTarget(_ db: SQLite) throws {
        let target = LoudnessMeter.targetLevel
        // The column turns "-14.0" into "-14", so the numbers are compared and not the texts.
        guard try Self.settings(db, matching: Self.loudnessKey)[Self.loudnessKey].flatMap(Double.init) != target else { return }
        try db.transaction {
            try db.rows("UPDATE tracks SET loudness_gain_db=NULL WHERE loudness_gain_db IS NOT NULL")
            try db.rows("INSERT OR REPLACE INTO settings(key,value) VALUES('normalization_enabled','1'),(?,?)", [
                Self.loudnessKey, String(target)
            ])
        }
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
            // Windows knows half seconds. A value that was only rounded for this app is not a change.
            let old = try Self.settings(db, matching: "crossfade_secs")["crossfade_secs"].flatMap(Double.init)
            let isRounded = old.map(PlaybackEnhancements.crossfade) == enhancements.crossfade
            for (key, value) in values where key != "crossfade_secs" || !isRounded {
                try db.rows("INSERT OR REPLACE INTO settings(key,value) VALUES(?,?)", [key, value])
            }
        }
    }

    /// Throws for values that the Windows version would not have written. The import relies on that.
    static func readEQ(_ db: SQLite) throws -> EqualizerSettings {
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

    func storedDesign() throws -> AppDesignStyle? {
        let rows = try open().rows("SELECT value FROM settings WHERE key IN ('design','ui_design','design_style','theme_design')")
        return rows.compactMap { $0["value"].flatMap(AppDesignStyle.init(stored:)) }.first
    }

    private static func settings(_ db: SQLite, matching pattern: String) throws -> [String: String] {
        var values: [String: String] = [:]
        for row in try db.rows("SELECT key,value FROM settings WHERE key GLOB ?", [pattern]) {
            if let key = row["key"] { values[key] = row["value"] }
        }
        return values
    }
}
