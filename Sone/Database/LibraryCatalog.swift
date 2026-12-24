import Foundation

/// Songs of the library that belong to one album.
struct LibraryAlbum: Identifiable, Hashable {
    let id: String
    let title: String
    let artist: String
    var trackIDs: [String]
}

struct LibraryArtist: Identifiable, Equatable {
    let id: String
    let name: String
    var trackIDs: [String]
}

extension LibraryDatabase {
    /// Sorted by title.
    func albums() throws -> [LibraryAlbum] {
        var order: [String] = []
        var albums: [String: LibraryAlbum] = [:]
        for row in try open().rows("""
        SELECT id,title,artist,album,source FROM tracks WHERE preview=0 AND trim(album)!=''
        ORDER BY album COLLATE NOCASE,id
        """) {
            guard let id = row["id"], let title = row["album"] else { continue }
            let artist = Credits.primary(row["artist"] ?? "") ?? ""
            // The sites call a song without an album like the song itself.
            if row["source"] != "local", title == row["title"] { continue }
            let key = Credits.key(title) + "\n" + Credits.key(artist)
            if albums[key] == nil {
                order.append(key)
                albums[key] = LibraryAlbum(id: key, title: title, artist: artist, trackIDs: [])
            }
            albums[key]?.trackIDs.append(id)
        }
        return order.compactMap { albums[$0] }
    }

    /// Everyone who is named in a credit, sorted by name.
    func artists() throws -> [LibraryArtist] {
        let credits = try credits()
        var artists: [String: LibraryArtist] = [:]
        for row in try open().rows("SELECT id,artist FROM tracks WHERE preview=0 ORDER BY added_at DESC,id DESC") {
            guard let id = row["id"] else { continue }
            for name in credits.split(row["artist"] ?? "") {
                let key = Credits.key(name)
                artists[key, default: LibraryArtist(id: key, name: name, trackIDs: [])].trackIDs.append(id)
            }
        }
        return artists.values.sorted { $0.name.compare($1.name, options: .caseInsensitive) == .orderedAscending }
    }

    /// The page of a song on its site. Nil for a file.
    func page(of id: String) throws -> URL? {
        try open().rows("SELECT source_url FROM tracks WHERE id=? AND source!='local'", [id]).first?["source_url"]
            .flatMap(URL.init(string:))
    }

    /// YYYY-MM-DD from a mix, or only the year from the tags of a file.
    func releaseDate(of id: String) throws -> String? {
        let row = try open().rows("""
        SELECT (SELECT max(release_date) FROM mix_tracks WHERE track_id=tracks.id) AS date,year FROM tracks WHERE id=?
        """, [id]).first
        if let date = row?["date"], date.count == 10 { return date }
        return row?["year"].flatMap { $0.count == 4 ? $0 : nil }
    }
}
