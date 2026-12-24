import Combine
import Foundation

enum StatsPeriod: String, CaseIterable, Identifiable {
    case week, month

    var id: String { rawValue }
    /// Today is one of them.
    var days: Int { self == .week ? 7 : 30 }

    var titleKey: L10nKey {
        switch self {
        case .week: return .statsWeek
        case .month: return .statsMonth
        }
    }
}

/// Everything that the statistics show for one period. Counted from `play_history` the same way as on Windows.
struct ListeningStats: Equatable {
    struct Day: Identifiable, Equatable {
        /// YYYY-MM-DD in the time zone of the device.
        let date: String
        let minutes: Int
        var id: String { date }
    }

    struct TopTrack: Identifiable, Equatable {
        let id: String
        let title: String
        let artist: String
        let plays: Int
        /// Nil for a file that exists only on the computer of a backup.
        let playable: Track?
    }

    struct TopArtist: Identifiable, Equatable {
        let name: String
        let minutes: Int
        /// The song that was heard longest lends its cover.
        let track: Track?
        var id: String { Credits.key(name) }
    }

    let period: StatsPeriod
    let totalMinutes: Int
    /// The same number of days before.
    let previousMinutes: Int
    let playCount: Int
    /// One entry for every day, from old to new.
    let days: [Day]
    let topTracks: [TopTrack]
    let topArtists: [TopArtist]

    var isEmpty: Bool { playCount == 0 }
    /// More than zero means more than before.
    var change: Int { totalMinutes - previousMinutes }
    var averageMinutes: Int { Int((Double(totalMinutes) / Double(max(1, days.count))).rounded()) }
    /// 0 means less than one a day.
    var playsPerDay: Int { Int((Double(playCount) / Double(max(1, days.count))).rounded()) }
    var bestDay: Day? { days.max { $0.minutes < $1.minutes }.flatMap { $0.minutes > 0 ? $0 : nil } }

    /// Part of all plays, from 0 to 1.
    func share(of track: TopTrack) -> Double { Double(track.plays) / Double(max(1, playCount)) }

    /// Part of the listening time. A joint song counts for each of its artists, so the sum may exceed the total.
    func share(of artist: TopArtist) -> Double {
        Double(artist.minutes) / Double(max(1, totalMinutes, topArtists.reduce(0) { $0 + $1.minutes }))
    }
}

@MainActor
final class ListeningStatsService: ObservableObject {
    @Published private(set) var period: StatsPeriod = .week
    @Published private(set) var stats: ListeningStats?
    @Published private(set) var isLoading = false
    @Published private(set) var problem: L10nKey?
    /// Played songs, each one once, the last one first.
    @Published private(set) var recent: [Track] = []

    private var run = 0

    func choose(_ period: StatsPeriod) async {
        self.period = period
        await load()
    }

    /// The last call wins, the numbers of an older one are dropped.
    func load() async {
        run += 1
        let current = run
        isLoading = true
        let result = await Result { try await LibraryDatabase.shared.listeningStats(period) }
        guard current == run else { return }
        isLoading = false
        switch result {
        case .success(let stats): (self.stats, problem) = (stats, nil)
        case .failure: problem = .statsFailed
        }
    }

    func reset() {
        run += 1
        period = .week
        (stats, recent, problem, isLoading) = (nil, [], nil, false)
    }

    /// The old list stays if the library cannot be read.
    func loadRecent() async {
        guard let tracks = try? await LibraryDatabase.shared.recentTracks(), tracks != recent else { return }
        recent = tracks
    }
}

extension LibraryDatabase {
    func recentTracks(limit: Int = 100) throws -> [Track] {
        try open().rows("""
        SELECT \(Self.trackColumns) FROM (
          SELECT track_id,max(started_at) AS last,max(id) AS entry FROM play_history
          WHERE track_id IS NOT NULL GROUP BY track_id
        ) h JOIN tracks t ON t.id=h.track_id ORDER BY h.last DESC,h.entry DESC LIMIT ?
        """, [String(limit)]).compactMap(Self.track)
    }

    private static let topCount = 5
    /// An artist has to be heard for this many seconds to appear in the list.
    private static let artistThreshold = 30.0

    func listeningStats(_ period: StatsPeriod) throws -> ListeningStats {
        let db = try open()
        /// Midnight at the start of the period that has `days` days.
        func start(_ days: Int) throws -> String {
            guard let start = try db.rows("""
            SELECT unixepoch('now','localtime','start of day',?||' days','utc') AS start
            """, [String(1 - days)]).first?["start"] else { throw LibraryFailure.invalid }
            return start
        }
        let since = try start(period.days)
        guard let sums = try db.rows("""
        SELECT CAST(round(total(listened_sec) FILTER(WHERE started_at>=CAST(?1 AS INTEGER))/60) AS INTEGER) AS total,
          CAST(round(total(listened_sec) FILTER(WHERE started_at<CAST(?1 AS INTEGER))/60) AS INTEGER) AS previous,
          count(*) FILTER(WHERE started_at>=CAST(?1 AS INTEGER)) AS plays
        FROM play_history WHERE started_at>=CAST(?2 AS INTEGER)
        """, [since, try start(period.days * 2)]).first else { throw LibraryFailure.invalid }
        func number(_ text: String?) -> Int { Int(text ?? "") ?? 0 }

        let days = try db.rows("""
        WITH RECURSIVE dates(d) AS (
          SELECT date(CAST(?1 AS INTEGER),'unixepoch','localtime')
          UNION ALL SELECT date(d,'+1 day') FROM dates WHERE d<date('now','localtime')
        ), sums AS (
          SELECT date(started_at,'unixepoch','localtime') AS day,total(listened_sec) AS secs
          FROM play_history WHERE started_at>=CAST(?1 AS INTEGER) GROUP BY day
        )
        SELECT d,CAST(round(coalesce(secs,0)/60) AS INTEGER) AS minutes FROM dates LEFT JOIN sums ON d=day ORDER BY d
        """, [since]).map { ListeningStats.Day(date: $0["d"] ?? "", minutes: number($0["minutes"])) }

        let topTracks = try db.rows("""
        SELECT \(Self.trackColumns),h.plays FROM (
          SELECT track_id,count(*) AS plays,total(listened_sec) AS secs FROM play_history
          WHERE started_at>=CAST(? AS INTEGER) AND track_id IS NOT NULL GROUP BY track_id
        ) h JOIN tracks t ON t.id=h.track_id ORDER BY h.plays DESC,h.secs DESC,t.id LIMIT \(Self.topCount)
        """, [since]).map { row in
            ListeningStats.TopTrack(
                id: row["id"] ?? "", title: row["title"] ?? "", artist: row["artist"] ?? "",
                plays: number(row["plays"]), playable: Self.track(row)
            )
        }
        return ListeningStats(
            period: period, totalMinutes: number(sums["total"]), previousMinutes: number(sums["previous"]),
            playCount: number(sums["plays"]), days: days, topTracks: topTracks, topArtists: try topArtists(since: since)
        )
    }

    private func topArtists(since: String) throws -> [ListeningStats.TopArtist] {
        let credits = try credits()
        var artists: [String: (name: String, seconds: Double, best: Double, track: String)] = [:]
        for row in try open().rows("""
        SELECT t.artist,t.id,total(h.listened_sec) AS secs FROM play_history h JOIN tracks t ON t.id=h.track_id
        WHERE h.started_at>=CAST(? AS INTEGER) GROUP BY t.id
        """, [since]) {
            guard let id = row["id"], let seconds = Double(row["secs"] ?? "") else { continue }
            for name in credits.split(row["artist"] ?? "") {
                var entry = artists[Credits.key(name)] ?? (name, 0, 0, id)
                entry.seconds += seconds
                if seconds > entry.best { (entry.best, entry.track) = (seconds, id) }
                artists[Credits.key(name)] = entry
            }
        }
        let top = artists.values.filter { $0.seconds >= Self.artistThreshold }
            .sorted { ($1.seconds, $0.name) < ($0.seconds, $1.name) }
            .prefix(Self.topCount)
        let covers = Dictionary(try tracks(top.map(\.track)).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return top.map {
            ListeningStats.TopArtist(name: $0.name, minutes: Int(($0.seconds / 60).rounded()), track: covers[$0.track])
        }
    }
}
