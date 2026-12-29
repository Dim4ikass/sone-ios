import Foundation

/// Shared with Android, independent of track favorites, playlists and library pins.
/// Local track IDs are resolved afresh as they can change after importing a backup.
private struct AlbumLike: Codable {
    static let prefix = "liked_album:"
    let title: String
    let artist: String
    let deezerId: Int64?
    var artistId: Int64?
    var coverUrl: String?
    let date: String?
    let type: String?

    init(_ album: LibraryAlbum) {
        title = album.title
        artist = album.artist
        deezerId = album.release?.id
        coverUrl = Self.publicCover(album.release?.cover)
        date = album.release?.date
        type = album.release?.type
    }

    var key: String {
        if let deezerId { return Self.prefix + "deezer:\(deezerId)" }
        return Self.prefix + "local:" + LibraryAlbum.localID(title: title, artist: artist)
    }

    /// Rebuild only the two public Deezer image paths accepted by both mobile clients.
    private static func publicCover(_ address: String?) -> String? {
        guard let address else { return nil }
        let path = String(address.prefix { $0 != "?" && $0 != "#" })
        let pattern = #"https://(?:e-cdns-images|cdn-images)[.]dzcdn[.]net/images/cover/[a-fA-F0-9]{32}/[0-9]{2,4}x[0-9]{2,4}-000000-80-0-0[.]jpg"#
        guard path.range(of: pattern, options: .regularExpression) == path.startIndex..<path.endIndex,
              let slash = path.lastIndex(of: "/") else { return nil }
        return String(path[...slash]) + "250x250-000000-80-0-0.jpg"
    }

    static func read(_ row: SQLRow) -> Self? {
        guard let key = row["key"], let json = row["value"], json.utf16.count <= 16_384,
              var like = try? JSONDecoder().decode(Self.self, from: Data(json.utf8)),
              !Credits.key(like.title).isEmpty, key == like.key, (like.deezerId ?? 1) > 0 else { return nil }
        like.coverUrl = like.deezerId == nil ? nil : publicCover(like.coverUrl)
        return like
    }

    var album: LibraryAlbum {
        if let id = deezerId {
            let release = DeezerRelease(id: id, title: title, cover: coverUrl, date: date, type: type ?? "album")
            return LibraryAlbum(release: release, artist: artist)
        }
        return LibraryAlbum(id: LibraryAlbum.localID(title: title, artist: artist),
                            title: title, artist: artist, trackIDs: [])
    }

    func encoded() throws -> String {
        String(decoding: try JSONEncoder().encode(self), as: UTF8.self)
    }
}

extension LibraryDatabase {
    /// Called within the backup transaction. Only the exported copy may have existing rows removed.
    static func transferAlbumLikes(_ db: SQLite, importing: Bool) throws {
        let query = importing
            ? "SELECT key,value FROM incoming.settings WHERE key GLOB 'liked_album:*' AND length(value)<=16384"
            : "SELECT key,value FROM main.settings WHERE key GLOB 'liked_album:*' AND length(value)<=16384"
        let rows = try db.rows(query)
        if !importing { try db.rows("DELETE FROM main.settings WHERE key GLOB 'liked_album:*'") }
        for row in rows {
            guard let like = AlbumLike.read(row) else { continue }
            let json = try like.encoded()
            guard json.utf16.count <= 16_384 else { continue }
            try db.rows("INSERT OR IGNORE INTO main.settings(key,value) VALUES(?,?)", [like.key, json])
        }
    }

    func likedAlbums() throws -> [String: LibraryAlbum] {
        var result: [String: LibraryAlbum] = [:]
        for row in try open().rows("SELECT key,value FROM settings WHERE key GLOB 'liked_album:*'") {
            guard let album = AlbumLike.read(row)?.album else { continue }
            result[album.id] = album
        }
        return result
    }

    @discardableResult
    func setLike(_ album: LibraryAlbum, liked: Bool) throws -> LibraryAlbum? {
        let like = AlbumLike(album)
        if liked {
            let json = try like.encoded()
            guard json.utf16.count <= 16_384 && !Credits.key(album.title).isEmpty else { throw LibraryFailure.invalid }
            try open().rows("INSERT OR REPLACE INTO settings(key,value) VALUES(?,?)", [like.key, json])
            return like.album
        }
        try open().rows("DELETE FROM settings WHERE key=?", [like.key])
        return nil
    }
}
