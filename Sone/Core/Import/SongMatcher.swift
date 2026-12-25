import Foundation

/// Finds songs that are only known by their names. Deezer comes first, because it has the right spelling, the album and
/// the cover. What it does not know is looked for on YouTube and SoundCloud.
enum SongMatcher {
    /// Deezer allows 50 questions in 5 seconds.
    private static let parallel = 4
    private static let attempts = 3

    /// - Parameter progress: From 0 to 1. Called from any thread.
    /// - Returns: What was found, in the order of `lines`.
    static func find(_ lines: [SongLine], progress: @escaping @Sendable (Double) async -> Void) async throws -> [OnlineTrack] {
        let counter = Counter(total: lines.count)
        let answers = try await lines.concurrentMap(limit: parallel) { line in
            let answer = await Result { try await find(line) }
            await progress(await counter.next())
            return answer
        }
        try Task.checkCancellation()
        let tracks = answers.compactMap { try? $0.get() }
        // Without any song, the reason matters: no network, or no such songs.
        if tracks.isEmpty {
            for case .failure(let error) in answers where error as? OnlineFailure != .noMatch { throw error }
        }
        return tracks
    }

    private actor Counter {
        private let total: Int
        private var done = 0

        init(total: Int) { self.total = total }

        func next() -> Double {
            done += 1
            return Double(done) / Double(max(total, 1))
        }
    }

    private static func find(_ line: SongLine) async throws -> OnlineTrack {
        var problem: Error?
        for source in [deezer, youtube, soundcloud] {
            do {
                if let track = try await patiently({ try await source(line) }) { return track }
            } catch {
                problem = problem ?? error
            }
        }
        throw problem ?? OnlineFailure.noMatch
    }

    /// Waits when a server asks for it, and after the app was asleep in the background.
    private static func patiently<T>(_ work: () async throws -> T) async throws -> T {
        for attempt in 1..<attempts {
            do {
                return try await work()
            } catch {
                guard error as? OnlineFailure == .rateLimited || error is URLError else { throw error }
                try await Task.sleep(for: .seconds(attempt * 2))
            }
        }
        return try await work()
    }

    // MARK: - Sources

    private static let deezer: @Sendable (SongLine) async throws -> OnlineTrack? = { line in
        let artist = Credits.primary(line.artist) ?? line.artist
        let rows = try await Deezer.rows("search/track", [("q", "\(artist) \(line.title)")], limit: 10)
        return best(rows.compactMap { Deezer.song($0, album: $0["album"])?.track }, for: line)
    }

    private static let youtube: @Sendable (SongLine) async throws -> OnlineTrack? = { line in
        best(try await OnlineSearch.tracks("\(line.artist) \(line.title)", on: .youtube), for: line)
    }

    private static let soundcloud: @Sendable (SongLine) async throws -> OnlineTrack? = { line in
        best(try await OnlineSearch.tracks("\(line.artist) \(line.title)", on: .soundcloud), for: line)
    }

    /// The same recording, or an upload that has at least every word of the title and one of the artist.
    static func best(_ tracks: [OnlineTrack], for line: SongLine) -> OnlineTrack? {
        let print = SongPrint(artist: line.artist, title: line.title, duration: line.duration)
        let same = tracks.first { SongPrint(artist: $0.artist, title: $0.title, duration: $0.duration).matches(print) }
        if let same { return same }
        let title = SongText.bareTitle(line.title).split(separator: " ").map(String.init)
        let artist = SongText.words(Credits.primary(line.artist) ?? line.artist)
        return SongRanking.candidates(tracks, artist: line.artist, title: line.title, duration: line.duration).first { track in
            let words = Set(SongText.words("\(track.artist) \(track.title)"))
            return title.allSatisfy(words.contains) && (artist.isEmpty || artist.contains(where: words.contains))
        }
    }
}
