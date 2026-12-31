import Foundation

/// Finds songs that are only known by their names. Deezer comes first, because it has the right spelling, the album and
/// the cover. What it does not know is looked for on YouTube and SoundCloud.
enum SongMatcher {
    typealias Source = @Sendable (SongLine) async throws -> OnlineTrack?
    struct IncompleteSearch: Error {
        let retryAfter: Date?
        var pendingSites: Int?
        var rateLimited = false
    }

    /// Only metadata belongs to the query. Duration, credits and edition belong to the individual line.
    actor Pages {
        private var pages: [String: Task<[OnlineTrack], Error>] = [:]
        private var completed: [String] = []

        func rows(_ site: OnlineSite, _ query: String,
                  load: @escaping @Sendable (String) async throws -> [OnlineTrack]) async throws -> [OnlineTrack] {
            try Task.checkCancellation()
            // Only reuse the exact outgoing query. Distinct editions can differ in casing and duration.
            let key = site.rawValue + ":" + query
            if let shared = pages[key] { return try await shared.value }
            let request = Task {
                try Task.checkCancellation()
                return try await load(query)
            }
            pages[key] = request
            do {
                let result = try await withTaskCancellationHandler {
                    try await request.value
                } onCancel: { request.cancel() }
                if completed.count >= 128 { pages.removeValue(forKey: completed.removeFirst()) }
                completed.append(key)
                return result
            } catch {
                pages.removeValue(forKey: key)
                throw error
            }
        }
    }

    /// One gate per import search endpoint. Playback and interactive searches never wait on it.
    actor Catalog {
        private let source: @Sendable (Catalog, SongLine, Pages) async throws -> OnlineTrack?
        private let cooldown: TimeInterval
        private var retryAfter: Date?
        private var failures = 0

        init(cooldown: TimeInterval = 30, _ source: @escaping Source) {
            self.source = { gate, line, _ in
                try await gate.perform { try await source(line) }
            }
            self.cooldown = cooldown
        }

        init(_ site: OnlineSite, load: @escaping @Sendable (String) async throws -> [OnlineTrack]) {
            cooldown = 30
            source = { gate, line, pages in
                let artist = site == .deezer ? Credits.primary(line.artist) ?? line.artist : line.artist
                // Charge the cooldown to a network request once, never to its cache hits or waiters.
                let rows = try await pages.rows(site, SongText.query(artist, line.title)) { query in
                    try await gate.perform { try await load(query) }
                }
                try Task.checkCancellation()
                return SongMatcher.best(rows, for: line)
            }
        }

        func search(_ line: SongLine, pages: Pages = Pages()) async throws -> OnlineTrack? {
            try await source(self, line, pages)
        }

        func perform<T: Sendable>(_ operation: @Sendable () async throws -> T) async throws -> T {
            try Task.checkCancellation()
            if let retryAfter, retryAfter > Date() { throw IncompleteSearch(retryAfter: retryAfter) }
            do {
                let result = try await operation()
                failures = 0
                return result
            } catch {
                try Task.checkCancellation()
                // HTTP has already exhausted its bounded attempts. Give other catalogs a turn.
                let wait: TimeInterval
                switch error {
                case OnlineFailure.refused(401), OnlineFailure.refused(403): wait = cooldown
                case OnlineFailure.refused(408), OnlineFailure.refused(500...599), OnlineFailure.unexpected:
                    failures += 1
                    guard failures >= 2 else { throw error }
                    wait = min(cooldown, 5)
                default: throw error
                }
                retryAfter = Date().addingTimeInterval(wait)
                throw IncompleteSearch(retryAfter: retryAfter)
            }
        }
    }

    private static let primary = Catalog(.deezer) { query in
        let rows = try await Deezer.rows("search/track", [("q", query)], limit: 20)
        return rows.compactMap { Deezer.song($0, album: $0["album"])?.track }
    }
    private static let catalogs = [
        primary,
        Catalog(.youtube) { try await YouTube.shared.search($0, limit: 20) },
        Catalog(.soundcloud) { try await SoundCloud.shared.search($0, limit: 20) }
    ]

    static func sources() -> [Source] {
        let pages = Pages()
        return catalogs.map { catalog in
            return { line in try await catalog.search(line, pages: pages) }
        }
    }

    static let artistPage: @Sendable (String) async throws -> [OnlineTrack] = { artist in
        try await primary.perform {
            let rows = try await Deezer.rows("search/track", [("q", "artist:\"\(artist)\"")], limit: 75)
            return rows.compactMap { Deezer.song($0, album: $0["album"])?.track }
        }
    }

    static func match(_ line: SongLine, using sources: [Source],
                      pendingSites: Int? = nil,
                      isOnline: @Sendable () -> Bool = { NetworkStatus.shared.isOnline }) async throws -> OnlineTrack {
        var problem: Error?
        var retryAfter: Date?
        var limited: OnlineFailure?
        let all = (1 << sources.count) - 1
        var remaining = (pendingSites ?? all) & all
        if remaining == 0 { remaining = all }
        for (index, source) in sources.enumerated() where remaining & (1 << index) != 0 {
            try Task.checkCancellation()
            do {
                let track = try await source(line)
                try Task.checkCancellation()
                if let track { return track }
                remaining &= ~(1 << index)
            } catch {
                try Task.checkCancellation()
                let code = (error as? URLError)?.code
                if error is CancellationError || code == .cancelled { throw CancellationError() }
                // One site timing out still leaves the other catalogs available on a working connection.
                if BulkImport.isOffline(error) || (code == .timedOut && !isOnline()) { throw error }
                switch error {
                case OnlineFailure.rateLimited, OnlineFailure.refused(429): limited = error as? OnlineFailure
                case OnlineFailure.noMatch: remaining &= ~(1 << index)
                case let partial as IncompleteSearch:
                    if let date = partial.retryAfter { retryAfter = max(retryAfter ?? date, date) }
                default: problem = problem ?? error
                }
            }
        }
        if remaining == 0 { throw OnlineFailure.noMatch }
        if remaining != all {
            throw IncompleteSearch(retryAfter: retryAfter, pendingSites: remaining, rateLimited: limited != nil)
        }
        if let limited { throw limited }
        throw problem ?? OnlineFailure.unexpected
    }

    /// An artist page may omit the requested edition. Only skip the title search on a literal match.
    static func exact(_ tracks: [OnlineTrack], for line: SongLine) -> OnlineTrack? {
        guard !line.artist.isEmpty, !line.title.isEmpty else { return nil }
        var nearest: OnlineTrack?
        var gap: TimeInterval = 1
        for candidate in tracks {
            // Text imports may omit duration. XML can include fractions of a catalog second.
            let delta = line.duration == 0 ? 0 : abs(candidate.duration - line.duration)
            guard delta < 1, delta <= gap, line.duration == 0 || candidate.duration > 0,
                  candidate.artist.caseInsensitiveCompare(line.artist) == .orderedSame,
                  candidate.title.caseInsensitiveCompare(line.title) == .orderedSame else { continue }
            if delta < gap || (!candidate.hasGenericCover && candidate.cover?.isEmpty == false) {
                nearest = candidate
                gap = delta
            }
        }
        return nearest
    }

    /// Tokenization can erase an entire artist or title made of symbols.
    static func best(_ tracks: [OnlineTrack], for line: SongLine) -> OnlineTrack? {
        if let nearest = exact(tracks, for: line) { return nearest }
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
        let version: [String]

        func matches(_ other: Recording) -> Bool {
            guard version == other.version, !artist.isEmpty else { return false }
            // Only interchange separators when every artist is present in the same order.
            if credits.count > 1 || other.credits.count > 1 { return credits == other.credits }
            return artist == other.artist
        }

        init(_ credit: String, _ title: String) {
            var name = SongText.words(Credits.primary(credit) ?? credit)
            while name.count > 1, let last = name.last, ["official", "topic", "vevo"].contains(last) { name.removeLast() }
            artist = name
            credits = Credits.key(credit).replacingOccurrences(of: " & ", with: ", ").components(separatedBy: ", ")
            // A word like "live" alone cannot identify a recording. Retain the venue, year, guest and mix name.
            var words = SongText.words(title)
            while words.count > 1, let last = words.last, Self.promo.contains(last) { words.removeLast() }
            version = words.contains(where: Self.editions.contains) ? words : [SongText.bareTitle(title)]
        }

        private static let promo: Set<String> = ["official", "video", "audio", "lyric", "lyrics", "music", "visualizer"]
        private static let editions: Set<String> = [
            "remix", "mix", "ремикс", "slowed", "reverb", "live", "лайв", "nightcore", "cover", "кавер",
            "karaoke", "караоке", "instrumental", "acoustic", "extended", "edit", "demo", "remaster", "remastered",
            "sped", "spedup", "speed", "speedup", "unplugged", "feat", "ft", "featuring"
        ]
    }

    /// The looser check used by LinkRepair for a track whose previous upload is unavailable.
    static func fits(_ track: OnlineTrack, _ line: SongLine) -> Bool {
        let title = SongText.bareTitle(line.title).split(separator: " ").map(String.init)
        let artist = SongText.words(Credits.primary(line.artist) ?? line.artist)
        let words = Set(SongText.words("\(track.artist) \(track.title)"))
        return title.allSatisfy(words.contains) && (artist.isEmpty || artist.contains(where: words.contains))
    }
}
