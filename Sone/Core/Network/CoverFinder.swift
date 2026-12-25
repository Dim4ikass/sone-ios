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
    func songsWithoutCover(except known: Set<String>, limit: Int) throws -> [CoverlessSong] {
        let json = String(decoding: try JSONEncoder().encode(Array(known)), as: UTF8.self)
        return try open().rows("""
        SELECT id,source,external_id,title,artist,duration_sec FROM tracks
        WHERE source!='local' AND preview=0 AND cover_path IS NULL AND (cover_url IS NULL OR generic_cover=1)
          AND id NOT IN (SELECT CAST(value AS INTEGER) FROM json_each(?))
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
                WHERE id=? AND (cover_url IS NULL OR generic_cover=1)
                """, [address, id])
            }
        }
    }
}
