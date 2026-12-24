import Foundation

/// What an import has changed.
struct PlaylistImportResult: Equatable {
    let playlistID: String
    /// The name in the library. The user may have renamed the playlist since the first import.
    let title: String
    let added: Int
    let total: Int
    let isPartial: Bool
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

    /// Adds a song at the end. One that is in the list already stays where it is.
    func add(_ track: String, toPlaylist id: String) throws {
        let db = try open()
        try db.transaction {
            try db.rows("UPDATE tracks SET preview=0 WHERE id=? AND preview=1", [track])
            try Self.append(track, to: id, in: db)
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
                playlistID: id, title: title, added: added, total: playlist.tracks.count, isPartial: playlist.isPartial
            )
        }
    }
}
