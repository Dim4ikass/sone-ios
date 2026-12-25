import Foundation

/// Finds songs that are only known by their names. Deezer comes first, because it has the right spelling, the album and
/// the cover. What it does not know is looked for on YouTube and SoundCloud.
enum SongMatcher {
    /// The song of one line. `BulkImport` goes through whole lists, `RequestLimiter` waits when a server asks for it.
    static let find: @Sendable (SongLine) async throws -> OnlineTrack = { line in
        var problem: Error?
        for source in [deezer, youtube, soundcloud] {
            do {
                if let track = try await source(line) { return track }
            } catch {
                // Without a connection the other sources would only take the same time again.
                if BulkImport.isOffline(error) { throw error }
                try Task.checkCancellation()
                problem = problem ?? error
            }
        }
        throw problem ?? OnlineFailure.noMatch
    }

    // MARK: - Sources

    private static let deezer: @Sendable (SongLine) async throws -> OnlineTrack? = { line in
        let artist = Credits.primary(line.artist) ?? line.artist
        let rows = try await Deezer.rows("search/track", [("q", SongText.query(artist, line.title))], limit: 10)
        return best(rows.compactMap { Deezer.song($0, album: $0["album"])?.track }, for: line)
    }

    private static let youtube: @Sendable (SongLine) async throws -> OnlineTrack? = { line in
        best(try await OnlineSearch.tracks(SongText.query(line.artist, line.title), on: .youtube), for: line)
    }

    private static let soundcloud: @Sendable (SongLine) async throws -> OnlineTrack? = { line in
        best(try await OnlineSearch.tracks(SongText.query(line.artist, line.title), on: .soundcloud), for: line)
    }

    /// The same recording, or an upload that has at least every word of the title and one of the artist.
    static func best(_ tracks: [OnlineTrack], for line: SongLine) -> OnlineTrack? {
        let print = SongPrint(artist: line.artist, title: line.title, duration: line.duration)
        let same = tracks.first { SongPrint(artist: $0.artist, title: $0.title, duration: $0.duration).matches(print) }
        if let same { return same }
        return SongRanking.candidates(tracks, artist: line.artist, title: line.title, duration: line.duration)
            .first { fits($0, line) }
    }

    /// Every word of the title and at least one of the artist.
    static func fits(_ track: OnlineTrack, _ line: SongLine) -> Bool {
        let title = SongText.bareTitle(line.title).split(separator: " ").map(String.init)
        let artist = SongText.words(Credits.primary(line.artist) ?? line.artist)
        let words = Set(SongText.words("\(track.artist) \(track.title)"))
        return title.allSatisfy(words.contains) && (artist.isEmpty || artist.contains(where: words.contains))
    }
}
