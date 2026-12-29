import Foundation

struct DeezerArtist: Identifiable, Equatable {
    let id: Int64
    let name: String
    let cover: String?
    let fans: Int64

    /// The same photo, larger. The size is a part of the address.
    var photo: String? { cover?.replacingOccurrences(of: "/250x250-", with: "/500x500-") }
}

struct DeezerRelease: Hashable {
    let id: Int64
    let title: String
    let cover: String?
    /// YYYY-MM-DD.
    let date: String?
    /// "album", "single", "ep" or "compile".
    let type: String
}

struct DeezerSong: Equatable, Codable {
    let id: Int64
    let artist: String
    let title: String
    let album: String
    let cover: String?
    let duration: Int64
    var date: String?
}

/// What Deezer knows about one artist.
struct DeezerCatalog {
    let artist: DeezerArtist
    let releases: [DeezerRelease]
    let popular: [DeezerSong]
    let related: [DeezerArtist]
}

/// The public catalog of Deezer. Nothing about the listener is sent, only names and numbers of artists.
enum Deezer {
    private static let api = "https://api.deezer.com/"

    static func get(_ path: String, _ query: [(String, String)] = [], language: String? = nil) async throws -> JSON {
        var request = URLRequest(url: try HTTP.url(api + path, query))
        if let language { request.setValue(language, forHTTPHeaderField: "Accept-Language") }
        return try JSON(await HTTP.data(request) { data in
            // A refusal comes with status 200. It is short, so long answers need not be read twice.
            guard data.count > 1000 || (try? JSON(data))?["error"]["code"].int != 4 else { throw OnlineFailure.rateLimited }
        })
    }

    static func rows(_ path: String, _ query: [(String, String)] = [], limit: Int) async throws -> [JSON] {
        try await get(path, query + [("limit", String(limit))])["data"].list
    }

    // MARK: - Artists

    /// By number, or the best-known artist with exactly this name.
    static func artist(_ name: String, id: Int64?) async throws -> DeezerArtist? {
        if let id { return artist(try await get("artist/\(id)")) }
        let wanted = Credits.key(name)
        return try await rows("search/artist", [("q", name)], limit: 10)
            .compactMap(artist)
            .filter { Credits.key($0.name) == wanted }
            .max { $0.fans < $1.fans }
    }

    /// Without looking at the number of fans, the way the mixes do it.
    static func artistID(_ name: String) async throws -> Int64? {
        try await rows("search/artist", [("q", name)], limit: 5)
            .first { $0["name"].string.map(MixText.artistKey) == name }?["id"].int
    }

    static func related(_ id: Int64, limit: Int) async throws -> [DeezerArtist] {
        try await rows("artist/\(id)/related", limit: limit).compactMap(artist)
    }

    static func artist(_ row: JSON) -> DeezerArtist? {
        guard let id = row["id"].int, let name = row["name"].string else { return nil }
        // Artists without a photo have an address with an empty name in it.
        let cover = row["picture_medium"].string.flatMap { $0.contains("/artist//") ? nil : $0 }
        return DeezerArtist(id: id, name: name, cover: cover, fans: row["nb_fan"].int ?? 0)
    }

    static func catalog(_ name: String, id: Int64?, today: String) async throws -> DeezerCatalog? {
        guard let artist = try await artist(name, id: id) else { return nil }
        async let top = rows("artist/\(artist.id)/top", limit: 30)
        async let related = related(artist.id, limit: 20)
        // Announced releases cannot be played yet.
        let releases = try await releases(artist.id, pages: 3).filter { ($0.date ?? "") <= today }
        return DeezerCatalog(
            artist: artist,
            releases: newestFirst(releases),
            popular: try await top.compactMap { song($0, album: $0["album"]) },
            related: (try? await related) ?? []
        )
    }

    // MARK: - Releases

    /// The clean and the explicit edition count as one.
    static func releases(_ artist: Int64, pages: Int = 1) async throws -> [DeezerRelease] {
        let size = 100
        var result: [DeezerRelease] = []
        var seen: Set<[String]> = []
        for page in 0..<pages {
            let rows = try await rows("artist/\(artist)/albums", [("index", String(page * size))], limit: size)
            for release in rows.compactMap(release)
            where seen.insert([Credits.key(release.title), release.date ?? "", release.type]).inserted {
                result.append(release)
            }
            if rows.count < size { break }
        }
        return result
    }

    /// Entries without a date go to the end, and equal dates keep their order.
    static func newestFirst(_ releases: [DeezerRelease]) -> [DeezerRelease] {
        releases.enumerated()
            .sorted { ($0.element.date ?? "", $1.offset) > ($1.element.date ?? "", $0.offset) }
            .map(\.element)
    }

    static func songs(of release: Int64, limit: Int = 100) async throws -> [DeezerSong] {
        let album = try await get("album/\(release)")
        guard album["id"].int == release else { throw OnlineFailure.unavailable }
        return try await rows("album/\(release)/tracks", limit: limit).compactMap { song($0, album: album) }
    }

    private static func release(_ row: JSON) -> DeezerRelease? {
        guard let id = row["id"].int, let title = row["title"].string else { return nil }
        // Unknown dates arrive as zeros.
        let date = row["release_date"].string.flatMap { $0.count == 10 && !$0.hasPrefix("0000") ? $0 : nil }
        return DeezerRelease(
            id: id, title: title, cover: albumCover(row), date: date, type: row["record_type"].string ?? "album"
        )
    }

    // MARK: - Playlists

    static func playlist(_ kind: PlaylistLink.Kind, _ id: String, key: String) async throws -> ImportedPlaylist {
        let info = try await get("\(kind.rawValue)/\(id)")
        guard info["id"].int.map(String.init) == id, let title = info["title"].string else { throw OnlineFailure.unavailable }
        guard kind != .track else {
            return ImportedPlaylist(key: key, title: title, tracks: [song(info, album: info["album"])].compactMap { $0?.track })
        }
        let size = 100
        var songs: [DeezerSong] = []
        for start in stride(from: 0, to: PlaylistImporter.limit, by: size) {
            let page = try await get("\(kind.rawValue)/\(id)/tracks", [("index", String(start)), ("limit", String(size))])
            songs += page["data"].list.compactMap { song($0, album: kind == .album ? info : $0["album"]) }
            if page["next"].string == nil { break }
        }
        let total = Int(info["nb_tracks"].int ?? 0)
        return ImportedPlaylist(key: key, title: title, tracks: songs.map(\.track), isPartial: total > PlaylistImporter.limit)
    }

    // MARK: - Songs

    static func top(_ artist: Int64, limit: Int) async throws -> [DeezerSong] {
        try await rows("artist/\(artist)/top", limit: limit).compactMap { song($0, album: $0["album"]) }
    }

    /// Artist ID of a Deezer track.
    static func trackArtistID(_ id: Int64) async throws -> Int64? {
        try await get("track/\(id)")["artist"]["id"].int
    }

    /// Songs of this artist and of similar ones, mixed.
    static func radio(_ artist: Int64, limit: Int) async throws -> [DeezerSong] {
        try await rows("artist/\(artist)/radio", limit: limit).compactMap { song($0, album: $0["album"]) }
    }

    static func songs(of release: DeezerRelease, limit: Int) async throws -> [DeezerSong] {
        try await rows("album/\(release.id)/tracks", limit: limit).compactMap {
            song($0, title: release.title, cover: release.cover, date: release.date)
        }
    }

    static func song(_ row: JSON, album: JSON) -> DeezerSong? {
        song(row, title: album["title"].string, cover: albumCover(album), date: album["release_date"].string)
    }

    /// Some album and track responses omit the medium picture or contain an empty image ID.
    static func albumCover(_ row: JSON) -> String? {
        for field in ["cover_medium", "cover_big", "cover_xl", "cover_small", "cover"] {
            if let address = row[field].string, RemoteCovers.isAllowed(address) { return address }
        }
        guard let id = row["md5_image"].string, id.utf8.count == 32, id.allSatisfy(\.isHexDigit) else { return nil }
        return "https://cdn-images.dzcdn.net/images/cover/\(id)/250x250-000000-80-0-0.jpg"
    }

    private static func song(_ row: JSON, title album: String?, cover: String?, date: String?) -> DeezerSong? {
        guard let id = row["id"].int, let title = row["title"].string, let artist = row["artist"]["name"].string,
              let duration = row["duration"].int, duration >= 0
        else { return nil }
        return DeezerSong(
            id: id, artist: artist, title: title, album: album ?? title, cover: cover ?? albumCover(row), duration: duration, date: date
        )
    }
}

extension DeezerSong {
    var track: OnlineTrack {
        OnlineTrack(
            site: .deezer, id: String(id), page: "https://www.deezer.com/track/\(id)", title: title, artist: artist,
            album: album, duration: TimeInterval(duration), cover: cover.map(CoverAddress.best)
        )
    }
}
