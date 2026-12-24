import Foundation

/// Finds out when a track came out: YYYY-MM-DD, or only the year.
actor ReleaseDates {
    static let shared = ReleaseDates()

    /// Nil inside: nobody knows. Failed requests are not in here and are tried again.
    private var known: [Track.ID: String?] = [:]

    private init() {}

    func date(of track: Track) async -> String? {
        if let date = known[track.id] { return date }
        let stored = (try? await LibraryDatabase.shared.releaseDate(of: track.id)) ?? nil
        if let stored, stored.count == 10 { return remember(stored, for: track) }
        do {
            let found = try await online(track)
            // A year in the file wins over a later reissue.
            if let stored, found.map({ $0.prefix(4) > stored }) ?? true { return remember(stored, for: track) }
            return remember(found, for: track)
        } catch {
            return stored
        }
    }

    private func remember(_ date: String?, for track: Track) -> String? {
        known[track.id] = .some(date)
        return date
    }

    private func online(_ track: Track) async throws -> String? {
        if case .online(let song) = track.source, song.site == .deezer, let id = Int64(song.id),
           let date = try await Self.date(id) {
            return date
        }
        if let artist = track.artist.flatMap(Credits.primary), let date = try await Self.search(track, artist: artist) {
            return date
        }
        // The day of the upload. For most songs that only YouTube has, this is the release.
        if case .online(let song) = track.source, song.site == .youtube {
            return Self.checked(try await YouTube.shared.published(song.id))
        }
        return nil
    }

    /// Deezer has the same recording on albums, singles and collections. The first of them is the release.
    private static func search(_ track: Track, artist: String) async throws -> String? {
        let wanted = SongPrint(artist: artist, title: track.title, duration: track.duration)
        let query = "\(artist) \(SongText.bareTitle(track.title))"
        let songs = try await Deezer.rows("search", [("q", query)], limit: 15).compactMap { Deezer.song($0, album: $0["album"]) }
        let matching = songs.filter {
            wanted.matches(SongPrint(artist: $0.artist, title: $0.title, duration: TimeInterval($0.duration)))
        }
        return try await matching.prefix(6).concurrentMap { try await date($0.id) }.compactMap { $0 }.min()
    }

    private static func date(_ song: Int64) async throws -> String? {
        let answer = try await Deezer.get("track/\(song)")
        return checked(answer["release_date"].string ?? answer["album"]["release_date"].string)
    }

    /// Unknown dates arrive as zeros.
    private static func checked(_ text: String?) -> String? {
        text.flatMap { $0.count == 10 && !$0.hasPrefix("0000") ? $0 : nil }
    }
}
