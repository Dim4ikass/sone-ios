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

    /// Do not let a loose ranking fallback substitute another artist or another version of the recording.
    static func best(_ tracks: [OnlineTrack], for line: SongLine) -> OnlineTrack? {
        // Tokenization can erase an entire artist or title made of symbols.
        if !line.artist.isEmpty && !line.title.isEmpty {
            let literal = tracks.filter {
                $0.duration == line.duration && $0.artist.caseInsensitiveCompare(line.artist) == .orderedSame &&
                $0.title.caseInsensitiveCompare(line.title) == .orderedSame
            }
            if let exact = literal.first(where: { !$0.hasGenericCover && $0.cover?.isEmpty == false }) ?? literal.first {
                return exact
            }
        }
        let wanted = Recording(line.artist, line.title)
        let candidates = tracks.filter { candidate in
            let actual = Recording(candidate.artist, candidate.title)
            return actual == wanted && !wanted.artist.isEmpty
        }
        let print = SongPrint(artist: line.artist, title: line.title, duration: line.duration)
        let same = candidates.filter { SongPrint(artist: $0.artist, title: $0.title, duration: $0.duration).matches(print) }
        if let exact = same.first(where: { !$0.hasGenericCover && $0.cover?.isEmpty == false }) ?? same.first { return exact }
        return SongRanking.candidates(candidates, artist: line.artist, title: line.title, duration: line.duration)
            .first { candidate in
                let words = Set(SongText.words(candidate.title))
                let title = SongText.bareTitle(line.title).split(separator: " ").map(String.init)
                return !title.isEmpty && title.allSatisfy(words.contains)
            }
    }

    private struct Recording: Equatable {
        let artist: [String]
        let version: Set<String>

        init(_ credit: String, _ title: String) {
            var name = SongText.words(Credits.primary(credit) ?? credit)
            while name.count > 1, let last = name.last, ["official", "topic", "vevo"].contains(last) { name.removeLast() }
            artist = name
            let words = SongText.words(title)
            var markers = Set(words).intersection([
                "remix", "ремикс", "slowed", "reverb", "live", "лайв", "nightcore", "cover", "кавер",
                "karaoke", "караоке", "instrumental", "acoustic", "extended", "edit", "demo", "remaster", "remastered"
            ])
            if words.contains("sped") || words.contains("spedup") || words.joined(separator: " ").contains("speed up") {
                markers.insert("sped")
            }
            version = markers
        }
    }

    /// The looser check used by LinkRepair for a track whose previous upload is unavailable.
    static func fits(_ track: OnlineTrack, _ line: SongLine) -> Bool {
        let title = SongText.bareTitle(line.title).split(separator: " ").map(String.init)
        let artist = SongText.words(Credits.primary(line.artist) ?? line.artist)
        let words = Set(SongText.words("\(track.artist) \(track.title)"))
        return title.allSatisfy(words.contains) && (artist.isEmpty || artist.contains(where: words.contains))
    }
}
