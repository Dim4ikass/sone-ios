import Combine
import Foundation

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
        func number(_ text: String?) -> Int { Int(text ?? "") ?? 0 }

        // A curve needs a few points, even if the first song was heard today.
        let week = try start(7)
        let oldest = try period == .all ? db.rows("""
        SELECT unixepoch(min(started_at),'unixepoch','localtime','start of day','utc') AS start FROM play_history
        """).first?["start"] : nil
        var since = try period.days.map(start) ?? String(min(number(oldest ?? week), number(week)))
        var previous = try period.days.map { try start($0 * 2) } ?? since
        var until = String(Int(Date().timeIntervalSince1970) + 1)
        if let offset = period.monthsBack {
            // Derive all bounds from one local midnight, including short months and DST.
            guard let bounds = try db.rows("""
            SELECT unixepoch('now','localtime','start of month',?1||' months','utc') AS start,
                   unixepoch('now','localtime','start of month',?2||' months','utc') AS end,
                   unixepoch('now','localtime','start of month',?3||' months','utc') AS previous
            """, [String(-offset), String(1-offset), String(-1-offset)]).first,
                  let a = bounds["start"], let b = bounds["end"], let c = bounds["previous"] else {
                throw LibraryFailure.invalid
            }
            (since, until, previous) = (a, b, c)
        }

        guard let sums = try db.rows("""
        SELECT CAST(round(total(listened_sec) FILTER(WHERE started_at>=CAST(?1 AS INTEGER))/60) AS INTEGER) AS total,
          CAST(round(total(listened_sec) FILTER(WHERE started_at<CAST(?1 AS INTEGER))/60) AS INTEGER) AS previous,
          count(*) FILTER(WHERE started_at>=CAST(?1 AS INTEGER)) AS plays
        FROM play_history WHERE started_at>=CAST(?2 AS INTEGER) AND started_at<CAST(?3 AS INTEGER)
        """, [since, previous, until]).first else { throw LibraryFailure.invalid }

        let days = try db.rows("""
        WITH RECURSIVE dates(d) AS (
          SELECT date(CAST(?1 AS INTEGER),'unixepoch','localtime')
          UNION ALL SELECT date(d,'+1 day') FROM dates WHERE d<date(CAST(?2 AS INTEGER)-1,'unixepoch','localtime')
        ), sums AS (
          SELECT date(started_at,'unixepoch','localtime') AS day,total(listened_sec) AS secs,count(*) AS plays
          FROM play_history WHERE started_at>=CAST(?1 AS INTEGER) AND started_at<CAST(?2 AS INTEGER) GROUP BY day
        )
        SELECT d,coalesce(secs,0) AS secs,coalesce(plays,0) AS plays FROM dates LEFT JOIN sums ON d=day ORDER BY d
        """, [since, until]).map {
            ListeningStats.Day(date: $0["d"] ?? "", seconds: Double($0["secs"] ?? "") ?? 0, plays: number($0["plays"]))
        }
        let step = ListeningStats.Step(days: days.count)

        var hours = Array(repeating: 0, count: 24)
        for row in try db.rows("""
        SELECT CAST(strftime('%H',started_at,'unixepoch','localtime') AS INTEGER) AS hour,
          CAST(round(total(listened_sec)/60) AS INTEGER) AS minutes
        FROM play_history WHERE started_at>=CAST(? AS INTEGER) AND started_at<CAST(? AS INTEGER) GROUP BY hour
        """, [since, until]) where hours.indices.contains(number(row["hour"])) {
            hours[number(row["hour"])] = number(row["minutes"])
        }

        let topTracks = try db.rows("""
        SELECT \(Self.trackColumns),h.plays FROM (
          SELECT track_id,count(*) AS plays,total(listened_sec) AS secs FROM play_history
          WHERE started_at>=CAST(? AS INTEGER) AND started_at<CAST(? AS INTEGER) AND track_id IS NOT NULL GROUP BY track_id
        ) h JOIN tracks t ON t.id=h.track_id ORDER BY h.plays DESC,h.secs DESC,t.id LIMIT \(Self.topCount)
        """, [since, until]).map { row in
            ListeningStats.TopTrack(
                id: row["id"] ?? "", title: row["title"] ?? "", artist: row["artist"] ?? "",
                plays: number(row["plays"]), playable: Self.track(row)
            )
        }
        return ListeningStats(
            period: period, totalMinutes: number(sums["total"]),
            previousMinutes: period == .all ? nil : number(sums["previous"]), playCount: number(sums["plays"]),
            // The silent days that were only added for the curve do not lower the average.
            dayCount: period == .all ? days.count - (days.firstIndex { $0.plays > 0 } ?? 0) : days.count,
            step: step, buckets: ListeningStats.buckets(days, by: step), hours: hours, streak: try streak(),
            topTracks: topTracks, topArtists: try topArtists(since: since, until: until)
        )
    }

    private func streak() throws -> ListeningStats.Streak {
        // The numbers of the days do not know about months and summer time.
        let rows = try open().rows("""
        SELECT DISTINCT CAST(julianday(date(started_at,'unixepoch','localtime')) AS INTEGER) AS day,
          CAST(julianday(date('now','localtime')) AS INTEGER) AS today
        FROM play_history ORDER BY day DESC
        """)
        return ListeningStats.streak(rows.compactMap { Int($0["day"] ?? "") }, today: Int(rows.first?["today"] ?? "") ?? 0)
    }

    private func topArtists(since: String, until: String) throws -> [ListeningStats.TopArtist] {
        let credits = try credits()
        var artists: [String: (name: String, seconds: Double, best: Double, track: String)] = [:]
        for row in try open().rows("""
        SELECT t.artist,t.id,total(h.listened_sec) AS secs FROM play_history h JOIN tracks t ON t.id=h.track_id
        WHERE h.started_at>=CAST(? AS INTEGER) AND h.started_at<CAST(? AS INTEGER) GROUP BY t.id
        """, [since, until]) {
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
