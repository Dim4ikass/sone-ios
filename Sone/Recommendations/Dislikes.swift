import Foundation

/// A song or an artist that the recommendations leave out.
struct Dislike: Identifiable, Equatable {
    let type: String
    let key: String
    let title: String
    let artist: String

    var id: String { "\(type):\(key)" }
    var isArtist: Bool { type == "artist" }
}

extension LibraryDatabase {
    func dislike(_ id: String, blockArtist: Bool) throws {
        let db = try open()
        try db.transaction {
            guard let row = try db.rows("""
            SELECT title,artist,source||':'||coalesce(external_id,id) AS source_id FROM tracks WHERE id=?
            """, [id]).first, let title = row["title"], let artist = row["artist"] else { throw LibraryFailure.invalid }
            var entries = [("track", MixText.key(artist, title).stored, title, artist)]
            // The first name owns the track. Guests keep their own songs.
            if blockArtist, let key = MixText.artistKeys(artist).first {
                let name = (artist.components(separatedBy: ", ").first ?? artist).trimmingCharacters(in: .whitespaces)
                entries.append(("artist", key, "", name))
            }
            for (type, key, title, artist) in entries {
                try db.rows("""
                INSERT INTO disliked_recommendations(entity_type,key,title,artist,source_id) VALUES(?,?,?,?,?)
                ON CONFLICT(entity_type,key) DO NOTHING
                """, [type, key, title, artist, row["source_id"]])
            }
            let hidden = try hiddenMusic()
            for row in try db.rows("""
            SELECT DISTINCT t.id,t.artist,t.title FROM mix_tracks m JOIN tracks t ON t.id=m.track_id
            """) where hidden.covers(artist: row["artist"] ?? "", title: row["title"] ?? "") {
                try db.rows("DELETE FROM mix_tracks WHERE track_id=?", [row["id"]])
            }
            // A refresh that is waiting for Deezer right now was filtered without this entry.
            try db.rows("UPDATE settings SET value=value+1 WHERE key='mix_revision'")
        }
    }

    func removeDislike(_ entry: Dislike) throws {
        try open().rows("DELETE FROM disliked_recommendations WHERE entity_type=? AND key=?", [entry.type, entry.key])
    }

    func dislikes() throws -> [Dislike] {
        try open().rows("""
        SELECT entity_type,key,title,artist FROM disliked_recommendations ORDER BY created_at DESC,rowid DESC
        """).compactMap { row in
            guard let type = row["entity_type"], let key = row["key"] else { return nil }
            return Dislike(type: type, key: key, title: row["title"] ?? "", artist: row["artist"] ?? "")
        }
    }
}
