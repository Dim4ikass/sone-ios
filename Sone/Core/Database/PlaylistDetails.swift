import Foundation

/// The description and the own cover of a playlist.
///
/// Schema 7 has no column for a description, and an eighth one would lock out the Windows version. So it is a row of
/// `settings`, which every version keeps: the key is "playlist_note:<id>", the value a JSON string. Without the quotes
/// of JSON, the integer column would turn "007" into 7.
extension LibraryDatabase {
    static let notePrefix = "playlist_note:"
    static let noteLimit = 500

    /// By the ID of the playlist.
    func playlistNotes() throws -> [String: String] {
        var notes: [String: String] = [:]
        for row in try open().rows("SELECT key,value FROM settings WHERE key GLOB ?", [Self.notePrefix + "*"]) {
            // A backup may contain anything.
            guard let key = row["key"], let value = row["value"],
                  let note = try? JSONDecoder().decode(String.self, from: Data(value.utf8)) else { continue }
            notes[String(key.dropFirst(Self.notePrefix.count))] = String(note.prefix(Self.noteLimit))
        }
        return notes
    }

    /// - Parameter note: Empty takes the description away.
    func saveNote(_ note: String, ofPlaylist id: String) throws {
        let key = Self.notePrefix + id
        if note.isEmpty {
            try open().rows("DELETE FROM settings WHERE key=?", [key])
        } else {
            let json = String(decoding: try JSONEncoder().encode(String(note.prefix(Self.noteLimit))), as: UTF8.self)
            try open().rows("INSERT OR REPLACE INTO settings(key,value) VALUES(?,?)", [key, json])
        }
    }

    /// - Parameter path: From `PlaylistCoverStore`. Nil leads back to the cover that is made from the songs.
    /// - Returns: The cover until now.
    func saveCover(_ path: String?, ofPlaylist id: String) throws -> String? {
        let db = try open()
        let old = try db.rows("SELECT custom_cover_path FROM playlists WHERE id=?", [id]).first?["custom_cover_path"]
        try db.rows("UPDATE playlists SET custom_cover_path=? WHERE id=?", [path, id])
        return old
    }
}
