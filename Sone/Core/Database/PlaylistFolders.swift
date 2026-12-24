import Foundation

/// Groups playlists. The songs know nothing about it.
struct PlaylistFolder: Identifiable, Hashable {
    let id: String
    let title: String
}

/// The tables `folders` and `saved` are shared with the Windows version: `saved` lists what lies at the root there,
/// so a playlist in a folder is not in it.
extension LibraryDatabase {
    /// Sorted by title.
    func folders() throws -> [PlaylistFolder] {
        try open().rows("SELECT id,title FROM folders ORDER BY title COLLATE NOCASE,id").compactMap { row in
            guard let id = row["id"], let title = row["title"] else { return nil }
            return PlaylistFolder(id: id, title: title)
        }
    }

    /// Returns the ID of the new, empty folder.
    func createFolder(_ title: String) throws -> String {
        let db = try open()
        return try db.transaction {
            guard let id = try db.rows("""
            INSERT INTO folders(id,title) VALUES(lower(hex(randomblob(16))),?) RETURNING id
            """, [title]).first?["id"] else { throw LibraryFailure.invalid }
            try db.rows("INSERT OR IGNORE INTO saved(kind,id) VALUES('folder',?)", [id])
            return id
        }
    }

    func renameFolder(_ id: String, to title: String) throws {
        try open().rows("UPDATE folders SET title=? WHERE id=?", [title, id])
    }

    /// Its playlists go back to the root.
    func deleteFolder(_ id: String) throws {
        let db = try open()
        try db.transaction {
            try db.rows("""
            INSERT OR IGNORE INTO saved(kind,id) SELECT 'collection',id FROM playlists WHERE folder_id=?
            """, [id])
            // The schema sets `folder_id` to NULL.
            try db.rows("DELETE FROM folders WHERE id=?", [id])
            try db.rows("DELETE FROM saved WHERE kind='folder' AND id=?", [id])
        }
    }

    /// - Parameter folder: Nil takes the playlist out of its folder.
    func movePlaylist(_ id: String, toFolder folder: String?) throws {
        let db = try open()
        try db.transaction {
            try db.rows("UPDATE playlists SET folder_id=? WHERE id=?", [folder, id])
            if folder == nil {
                try db.rows("INSERT OR IGNORE INTO saved(kind,id) SELECT 'collection',id FROM playlists WHERE id=?", [id])
            } else {
                try db.rows("DELETE FROM saved WHERE kind='collection' AND id=?", [id])
            }
        }
    }
}
