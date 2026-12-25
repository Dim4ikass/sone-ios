import Foundation

/// What an import has changed.
struct PlaylistImportResult: Equatable {
    let playlistID: String
    /// The name in the library. The user may have renamed the playlist since the first import.
    let title: String
    var added: Int
    /// Length of the whole list, also when not every song was found.
    var total: Int
    let isPartial: Bool
    /// Why the rest of the list is missing.
    var stop: ImportStop? = nil
}

extension LibraryDatabase {
    // MARK: - Playlists of the user

    /// Returns the ID of the new, empty playlist.
    func createPlaylist(_ title: String) throws -> String {
        let db = try open()
        return try db.transaction {
            guard let id = try db.rows("""
            INSERT INTO playlists(id,title) VALUES(lower(hex(randomblob(16))),?) RETURNING id
            """, [title]).first?["id"] else { throw LibraryFailure.invalid }
            try db.rows("INSERT OR IGNORE INTO saved(kind,id) VALUES('collection',?)", [id])
            return id
        }
    }

    /// Adds songs at the end. One that is in the list already stays where it is.
    /// - Parameter moved: Songs of the list that go to its end instead, because the schema allows no second entry.
    func add(_ tracks: [String], toPlaylist id: String, moving moved: Set<String> = []) throws {
        let db = try open()
        try db.transaction {
            for track in moved {
                try db.rows("DELETE FROM playlist_tracks WHERE playlist_id=? AND track_id=?", [id, track])
            }
            for track in tracks {
                try db.rows("UPDATE tracks SET preview=0 WHERE id=? AND preview=1", [track])
                try Self.append(track, to: id, in: db)
            }
        }
    }

    func renamePlaylist(_ id: String, to title: String) throws {
        try open().rows("UPDATE playlists SET title=? WHERE id=?", [title, id])
    }

    /// The songs stay in the library.
    func deletePlaylist(_ id: String) throws {
        let db = try open()
        try db.transaction {
            try db.rows("DELETE FROM saved WHERE kind='collection' AND id=?", [id])
            try db.rows("DELETE FROM playlists WHERE id=?", [id])
            try saveNote("", ofPlaylist: id)
        }
    }

    func remove(_ tracks: Set<String>, fromPlaylist id: String) throws {
        let json = String(decoding: try JSONEncoder().encode(Array(tracks)), as: UTF8.self)
        try open().rows("""
        DELETE FROM playlist_tracks WHERE playlist_id=?
        AND track_id IN (SELECT CAST(value AS INTEGER) FROM json_each(?))
        """, [id, json])
    }

    /// Songs that `tracks` does not name, because they were added in the meantime, stay behind the others.
    func reorder(_ tracks: [String], inPlaylist id: String) throws {
        let json = String(decoding: try JSONEncoder().encode(tracks), as: UTF8.self)
        let db = try open()
        try db.transaction {
            let order = try db.rows("""
            SELECT p.track_id FROM playlist_tracks p
            LEFT JOIN json_each(?) j ON CAST(j.value AS INTEGER)=p.track_id
            WHERE p.playlist_id=? ORDER BY j.key IS NULL,j.key,p.position
            """, [json, id]).compactMap { $0["track_id"] }
            // No two songs may share a position, not even for a moment.
            guard let last = try db.rows("""
            SELECT coalesce(max(position),-1)+1 AS free FROM playlist_tracks WHERE playlist_id=?
            """, [id]).first?["free"].flatMap(Int.init) else { throw LibraryFailure.invalid }
            for start in [max(last, order.count), 0] {
                for (place, track) in order.enumerated() {
                    try db.rows("""
                    UPDATE playlist_tracks SET position=CAST(? AS INTEGER) WHERE playlist_id=? AND track_id=?
                    """, [String(start + place), id, track])
                }
            }
        }
    }

    /// Returns false when the song was there before.
    @discardableResult
    private static func append(_ track: String, to id: String, in db: SQLite) throws -> Bool {
        // Two entries of one list never share a time, the order must not depend on chance.
        try !db.rows("""
        INSERT INTO playlist_tracks(playlist_id,track_id,position,added_at)
        SELECT ?1,?2,coalesce(max(position),-1)+1,
         max(CAST(unixepoch('subsec')*1000 AS INTEGER),coalesce(max(added_at),0)+1)
        FROM playlist_tracks WHERE playlist_id=?1
        ON CONFLICT(playlist_id,track_id) DO NOTHING RETURNING position
        """, [id, track]).isEmpty
    }

    // MARK: - Playlists from elsewhere

    /// Makes a new playlist, or adds what is new to the one that came from the same source. The name,
    /// the folder and songs that the user added stay as they are.
    func save(_ playlist: ImportedPlaylist) throws -> PlaylistImportResult {
        guard !playlist.tracks.isEmpty else { throw PlaylistImportFailure.empty }
        let db = try open()
        return try db.transaction {
            guard let row = try db.rows("""
            INSERT INTO playlists(id,title,source_url) VALUES(lower(hex(randomblob(16))),?,?)
            ON CONFLICT(source_url) DO UPDATE SET source_url=excluded.source_url RETURNING id,title
            """, [playlist.title, playlist.key]).first, let id = row["id"], let title = row["title"] else {
                throw LibraryFailure.invalid
            }
            try db.rows("""
            INSERT OR IGNORE INTO saved(kind,id) SELECT 'collection',id FROM playlists WHERE id=? AND folder_id IS NULL
            """, [id])

            var added = 0
            for track in try insert(playlist.tracks, isPreview: false, into: db) where try Self.append(track, to: id, in: db) {
                added += 1
            }
            return PlaylistImportResult(
                playlistID: id, title: title, added: added, total: playlist.tracks.count,
                isPartial: playlist.isPartial
            )
        }
    }

    /// A time for the first of `count` songs that are going to be liked in portions. There is room for the others below
    /// it, and all of them are above the likes of today.
    func timeOfLikes(count: Int) throws -> Int64 {
        guard let time = try open().rows("""
        SELECT max(CAST(unixepoch('subsec')*1000 AS INTEGER),coalesce(max(added_at)+1,0)) AS free FROM favorites
        """).first?["free"].flatMap({ Int64($0) }) else { throw LibraryFailure.invalid }
        return time + Int64(count)
    }

    /// Likes songs from elsewhere. Those that were liked before stay in place.
    /// - Parameter time: Of the first song, from `timeOfLikes`. Every next one is a little older, because the list is
    ///   sorted by it, newest first.
    /// - Returns: How many are new.
    func addFavorites(_ songs: [OnlineTrack], at time: Int64) throws -> Int {
        let db = try open()
        return try db.transaction {
            try insert(songs, isPreview: false, into: db).enumerated().reduce(0) { count, song in
                let new = try db.rows("""
                INSERT INTO favorites(track_id,added_at) VALUES(?,CAST(? AS INTEGER))
                ON CONFLICT(track_id) DO NOTHING RETURNING track_id
                """, [song.element, String(time - Int64(song.offset))])
                return count + new.count
            }
        }
    }
}
