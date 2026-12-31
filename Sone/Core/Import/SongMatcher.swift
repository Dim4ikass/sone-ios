import Foundation

/// Finds songs that are only known by their names. Deezer comes first, because it has the right spelling, the album and
/// the cover. What it does not know is looked for on YouTube and SoundCloud.
enum SongMatcher {
    typealias Source = @Sendable (SongLine) async throws -> OnlineTrack?
    struct IncompleteSearch: Error {
        let retryAfter: Date?
    }

    /// One gate per import search endpoint. Playback and interactive searches never wait on it.
    actor Catalog {
        private let source: Source
        private let cooldown: TimeInterval
        private var retryAfter: Date?

        init(cooldown: TimeInterval = 30, _ source: @escaping Source) {
            self.source = source
            self.cooldown = cooldown
        }

        func search(_ line: SongLine) async throws -> OnlineTrack? {
            try await perform { [source] in try await source(line) }
        }

        func perform<T: Sendable>(_ operation: @Sendable () async throws -> T) async throws -> T {
            try Task.checkCancellation()
            if let retryAfter, retryAfter > Date() { throw IncompleteSearch(retryAfter: retryAfter) }
            do {
                return try await operation()
            } catch OnlineFailure.refused(let status) where status == 401 || status == 403 {
                // The provider has already performed its normal refresh, if supported.
                try Task.checkCancellation()
                retryAfter = Date().addingTimeInterval(cooldown)
                throw IncompleteSearch(retryAfter: retryAfter)
            }
        }
    }

    private static let primary = Catalog(deezer)
    private static let catalogs: [Source] = [primary, Catalog(youtube), Catalog(soundcloud)].map { catalog in
        return { line in try await catalog.search(line) }
    }

    static let artistPage: @Sendable (String) async throws -> [OnlineTrack] = { artist in
        try await primary.perform {
            let rows = try await Deezer.rows("search/track", [("q", "artist:\"\(artist)\"")], limit: 75)
            return rows.compactMap { Deezer.song($0, album: $0["album"])?.track }
        }
    }

    /// The song of one line. `BulkImport` goes through whole lists, `RequestLimiter` waits when a server asks for it.
    static let find: @Sendable (SongLine) async throws -> OnlineTrack = { line in
        try await match(line, using: catalogs)
    }

    static func match(_ line: SongLine, using sources: [Source],
                      isOnline: @Sendable () -> Bool = { NetworkStatus.shared.isOnline }) async throws -> OnlineTrack {
        var problem: Error?
        var retryAfter: Date?
        var limited: OnlineFailure?
        var answered = false
        for source in sources {
            try Task.checkCancellation()
            do {
                let track = try await source(line)
                try Task.checkCancellation()
                if let track { return track }
                answered = true
            } catch {
                try Task.checkCancellation()
                let code = (error as? URLError)?.code
                if error is CancellationError || code == .cancelled { throw CancellationError() }
                // One site timing out still leaves the other catalogs available on a working connection.
                if BulkImport.isOffline(error) || (code == .timedOut && !isOnline()) { throw error }
                switch error {
                case OnlineFailure.rateLimited, OnlineFailure.refused(429): limited = error as? OnlineFailure
                case OnlineFailure.noMatch, OnlineFailure.unavailable: answered = true
                case let partial as IncompleteSearch:
                    if let date = partial.retryAfter { retryAfter = min(retryAfter ?? date, date) }
                default: problem = problem ?? error
                }
            }
        }
        if let limited { throw limited }
        if answered, problem != nil || retryAfter != nil { throw IncompleteSearch(retryAfter: retryAfter) }
        if problem == nil, retryAfter != nil { throw OnlineFailure.unexpected }
        throw problem ?? OnlineFailure.noMatch
    }

    // MARK: - Sources

    private static let deezer: Source = { line in
        let artist = Credits.primary(line.artist) ?? line.artist
        let rows = try await Deezer.rows("search/track", [("q", SongText.query(artist, line.title))], limit: 20)
        return best(rows.compactMap { Deezer.song($0, album: $0["album"])?.track }, for: line)
    }

    private static let youtube: Source = { line in
        best(try await YouTube.shared.search(SongText.query(line.artist, line.title), limit: 20), for: line)
    }

    private static let soundcloud: Source = { line in
        best(try await SoundCloud.shared.search(SongText.query(line.artist, line.title), limit: 20), for: line)
    }

    /// Do not let a loose ranking fallback substitute another artist or another version of the recording.
    static func best(_ tracks: [OnlineTrack], for line: SongLine) -> OnlineTrack? {
        // Tokenization can erase an entire artist or title made of symbols.
        if !line.artist.isEmpty && !line.title.isEmpty {
            // XML can include milliseconds even when the catalog reports whole seconds.
            var nearest: OnlineTrack?
            var gap: TimeInterval = 1
            for candidate in tracks {
                let delta = abs(candidate.duration - line.duration)
                guard delta < 1, delta <= gap, delta == 0 || (candidate.duration > 0 && line.duration > 0),
                      candidate.artist.caseInsensitiveCompare(line.artist) == .orderedSame,
                      candidate.title.caseInsensitiveCompare(line.title) == .orderedSame else { continue }
                if delta < gap || (!candidate.hasGenericCover && candidate.cover?.isEmpty == false) {
                    nearest = candidate
                    gap = delta
                }
            }
            if let nearest { return nearest }
        }
        let wanted = Recording(line.artist, line.title)
        let title = SongText.bareTitle(line.title).split(separator: " ").map(String.init)
        guard !wanted.artist.isEmpty, !title.isEmpty else { return nil }
        let candidates = tracks.filter { candidate in
            let actual = Recording(candidate.artist, candidate.title)
            return actual.matches(wanted)
        }
        let print = SongPrint(artist: line.artist, title: line.title, duration: line.duration)
        let same = candidates.filter { SongPrint(artist: $0.artist, title: $0.title, duration: $0.duration).matches(print) }
        if let exact = same.first(where: { !$0.hasGenericCover && $0.cover?.isEmpty == false }) ?? same.first { return exact }
        return SongRanking.candidates(candidates, artist: line.artist, title: line.title, duration: line.duration)
            .first { candidate in
                let words = Set(SongText.words(candidate.title))
                return !title.isEmpty && title.allSatisfy(words.contains)
            }
    }

    private struct Recording {
        let artist: [String]
        let credits: [String]
        let version: Set<String>

        func matches(_ other: Recording) -> Bool {
            guard version == other.version, !artist.isEmpty else { return false }
            // Only interchange separators when every artist is present in the same order.
            if credits.count > 1, other.credits.count > 1 { return credits == other.credits }
            return artist == other.artist
        }

        init(_ credit: String, _ title: String) {
            var name = SongText.words(Credits.primary(credit) ?? credit)
            while name.count > 1, let last = name.last, ["official", "topic", "vevo"].contains(last) { name.removeLast() }
            artist = name
            credits = Credits.key(credit).replacingOccurrences(of: " & ", with: ", ").components(separatedBy: ", ")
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
