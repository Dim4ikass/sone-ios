import Foundation

/// A song of the library that came without a cover, for example from a CSV file.
struct CoverlessSong {
    let id: String
    let reference: OnlineReference
    let title: String
    let artist: String
    let duration: TimeInterval
}

/// Finds the cover of a single song. The picture of its playlist is never good enough.
enum CoverFinder {
    /// Nil when no source knows the song. Throws only when asking again later may help.
    static func cover(for song: CoverlessSong) async throws -> String? {
        let reference = song.reference
        if reference.site == .youtube, reference.id.range(of: #"^[A-Za-z0-9_-]{11}$"#, options: .regularExpression) != nil {
            return "https://i.ytimg.com/vi/\(reference.id)/hqdefault.jpg"
        }
        if reference.site == .deezer, !reference.id.isEmpty, reference.id.utf8.count <= 20,
           reference.id.utf8.allSatisfy({ (48...57).contains($0) }) {
            do {
                let row = try await Deezer.get("track/" + reference.id)
                if let address = Deezer.albumCover(row["album"]) ?? Deezer.albumCover(row) {
                    return CoverAddress.best(address)
                }
            } catch let error as OnlineFailure where error != .rateLimited {
                // A delisted track can still be found on another release.
            }
        }
        for source in [spotify, deezer, youtube] {
            do {
                if let address = try await source(song), RemoteCovers.isAllowed(address) {
                    return CoverAddress.best(address)
                }
            } catch let error as OnlineFailure where error != .rateLimited {
                // This source has no answer, the next one may have.
            }
        }
        return nil
    }

    /// The public preview of a link needs no account and names exactly this song.
    private static func spotify(_ song: CoverlessSong) async throws -> String? {
        guard song.reference.site == .spotify else { return nil }
        let page = "https://open.spotify.com/track/\(song.reference.id)"
        return try await HTTP.json(HTTP.url("https://open.spotify.com/oembed", [("url", page)]))["thumbnail_url"].string
    }

    private static func deezer(_ song: CoverlessSong) async throws -> String? {
        let wanted = SongPrint(artist: song.artist, title: song.title, duration: song.duration)
        let query = "\(Credits.primary(song.artist) ?? "") \(song.title)"
        return try await Deezer.rows("search/track", [("q", query)], limit: 10)
            .compactMap { Deezer.song($0, album: $0["album"])?.track }
            .first { $0.cover != nil && wanted.matches(SongPrint(artist: $0.artist, title: $0.title, duration: $0.duration)) }?
            .cover
    }

    private static func youtube(_ song: CoverlessSong) async throws -> String? {
        if song.reference.site == .youtube { return "https://i.ytimg.com/vi/\(song.reference.id)/hqdefault.jpg" }
        let found = try await OnlineSearch.tracks(SongText.query(song.artist, song.title), on: .youtube)
        return SongRanking.candidates(found, artist: song.artist, title: song.title, duration: song.duration).first?.cover
    }
}

extension LibraryDatabase {
    /// Newest first. Songs that only carry the picture of their playlist count as well.
    func songsWithoutCover(except known: Set<String>, limit: Int, priority: [String] = []) throws -> [CoverlessSong] {
        let ids = priority.isEmpty ? Array(known) : priority.filter { !known.contains($0) }
        let json = String(decoding: try JSONEncoder().encode(ids), as: UTF8.self)
        let selection = priority.isEmpty ? "NOT IN" : "IN"
        return try open().rows("""
        SELECT id,source,external_id,title,artist,duration_sec FROM tracks
        WHERE source!='local' AND preview=0 AND nullif(trim(cover_path),'') IS NULL
          AND (\(Self.missingArtwork))
          AND id \(selection) (SELECT CAST(value AS INTEGER) FROM json_each(?))
        ORDER BY added_at DESC,id DESC LIMIT CAST(? AS INTEGER)
        """, [json, String(limit)]).compactMap { row in
            guard let id = row["id"], let site = OnlineSite(rawValue: row["source"] ?? ""),
                  let external = row["external_id"], let title = row["title"] else { return nil }
            return CoverlessSong(
                id: id, reference: OnlineReference(site: site, id: external), title: title, artist: row["artist"] ?? "",
                duration: Double(row["duration_sec"] ?? "") ?? 0
            )
        }
    }

    func saveCovers(_ covers: [String: String]) throws {
        let db = try open()
        try db.transaction {
            for (id, address) in covers {
                try db.rows("""
                UPDATE tracks SET cover_url=?,generic_cover=0
                WHERE id=? AND nullif(trim(cover_path),'') IS NULL AND (\(Self.missingArtwork))
                """, [address, id])
            }
        }
    }

    // Older backups may contain an empty string or a Deezer URL without an image identifier.
    private static var missingArtwork: String {
        "nullif(trim(cover_url),'') IS NULL OR generic_cover=1 OR cover_url LIKE 'https://%.dzcdn.net/images/cover//%'"
    }
}
