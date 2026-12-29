import Foundation

/// Songs of the library that belong to one album.
struct LibraryAlbum: Identifiable, Hashable {
    let id: String
    let title: String
    let artist: String
    var trackIDs: [String]
    var release: DeezerRelease? = nil

    static func localID(title: String, artist: String) -> String {
        Credits.key(title) + "\n" + Credits.key(artist)
    }

    /// The catalog supplies current local track IDs, never the decision to list an album.
    static func liked(_ likes: [String: Self], in catalog: [Self]) -> [Self] {
        var result = likes
        for album in catalog where likes[album.id] != nil { result[album.id] = album }
        return result.values.sorted {
            let comparison = $0.title.localizedStandardCompare($1.title)
            return comparison == .orderedSame ? $0.id < $1.id : comparison == .orderedAscending
        }
    }
}

extension LibraryAlbum {
    init(release: DeezerRelease, artist: String) {
        self.init(id: "deezer:\(release.id)", title: release.title, artist: artist, trackIDs: [], release: release)
    }
}

struct LibraryArtist: Identifiable, Equatable {
    let id: String
    let name: String
    var trackIDs: [String]
    var deezerID: Int64? = nil
    var cover: String? = nil

    /// A subscription can exist without any songs in the local catalog.
    static func followed(_ subscriptions: [Subscription], in catalog: [Self]) -> [Self] {
        var result: [String: Self] = [:]
        for sub in subscriptions {
            result[sub.key] = Self(id: sub.key, name: sub.name, trackIDs: [], deezerID: sub.deezerID, cover: sub.cover)
        }
        for artist in catalog where result[artist.id] != nil { result[artist.id]?.trackIDs = artist.trackIDs }
        return result.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

extension LibraryDatabase {
    func likedAlbums(_ likes: [String: LibraryAlbum]) throws -> [LibraryAlbum] {
        if likes.isEmpty { return [] }
        return LibraryAlbum.liked(likes, in: try albums())
    }

    func followedArtists(_ subscriptions: [Subscription]) throws -> [LibraryArtist] {
        if subscriptions.isEmpty { return [] }
        return LibraryArtist.followed(subscriptions, in: try artists())
    }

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
            let key = LibraryAlbum.localID(title: title, artist: artist)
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
