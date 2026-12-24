import Foundation

struct EqualizerSettings {
    var enabled: Bool
    var preset: String
    var preamp: Double
    var bands: [Double]

    func validate() throws {
        guard ["music","bass_boosted","club","vocal","electronic","rock","late_night","custom"].contains(preset),
              (-24...6).contains(preamp), bands.count == 10,
              bands.allSatisfy({ (-12...12).contains($0) }) else { throw LibraryFailure.invalid }
    }
}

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

    func record(_ id: String, started: Date, seconds: Double, playlist: String? = nil) throws {
        guard seconds.isFinite, seconds > 0 else { return }
        try open().rows("INSERT INTO play_history(track_id,started_at,listened_sec,source_playlist_id) VALUES(?,?,?,?)",
                        [id, String(Int64(started.timeIntervalSince1970)), String(seconds), playlist])
    }

    func equalizer() throws -> EqualizerSettings { try readEQ(open()) }

    func readEQ(_ db: SQLite) throws -> EqualizerSettings {
        var settings: [String: String] = [:]
        for row in try db.rows("SELECT key,value FROM settings WHERE key GLOB 'eq_*'") {
            if let key = row["key"] { settings[key] = row["value"] }
        }
        guard let preset = settings["eq_preset"], let json = settings["eq_bands_json"],
              let preamp = Double(settings["eq_preamp_db"] ?? ""),
              let enabled = settings["eq_enabled"], ["0","1"].contains(enabled) else { throw LibraryFailure.invalid }
        let bands = try JSONDecoder().decode([Double].self, from: Data(json.utf8))
        let eq = EqualizerSettings(enabled: enabled == "1", preset: preset, preamp: preamp, bands: bands)
        try eq.validate()
        return eq
    }

    func saveEqualizer(_ eq: EqualizerSettings) throws {
        try eq.validate()
        let json = String(decoding: try JSONEncoder().encode(eq.bands), as: UTF8.self)
        let db = try open()
        try db.transaction {
            for (key, value) in ["eq_enabled": eq.enabled ? "1" : "0", "eq_preset": eq.preset,
                                 "eq_preamp_db": String(eq.preamp), "eq_bands_json": json] {
                try db.rows("INSERT OR REPLACE INTO settings(key,value) VALUES(?,?)", [key, value])
            }
        }
    }
}
