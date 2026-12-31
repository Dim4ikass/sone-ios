import Foundation

enum StatsPeriod: String, CaseIterable, Identifiable {
    case week, month, all, previousMonth, lastYear

    var monthsBack: Int? {
        switch self {
        case .previousMonth: return 1
        case .lastYear: return 12
        default: return nil
        }
    }

    var id: String { rawValue }
    /// Today is one of them. Nil for everything since the first song.
    var days: Int? {
        switch self {
        case .week: return 7
        case .month: return 30
        case .all, .previousMonth, .lastYear: return nil
        }
    }

    var titleKey: L10nKey {
        switch self {
        case .week: return .statsWeek
        case .month: return .statsMonth
        case .all: return .statsAll
        case .previousMonth: return .statsPreviousMonth
        case .lastYear: return .statsLastYear
        }
    }
}

/// Everything that the statistics show for one period. Week and month are counted from `play_history` the same way as on
/// Windows, the rest exists only here.
struct ListeningStats: Equatable {
    /// One local day of the history, including those without music.
    struct Day: Equatable {
        /// YYYY-MM-DD in the time zone of the device.
        let date: String
        let seconds: Double
        let plays: Int
    }

    /// How many days one point of the chart stands for.
    enum Step: Equatable {
        case day, week, month

        /// Few enough points to hit one with a finger, and enough for a curve.
        init(days: Int) {
            self = days <= 45 ? .day : days <= 300 ? .week : .month
        }
    }

    /// A point of the chart.
    struct Bucket: Identifiable, Equatable {
        /// Days as in `Day`, both included.
        let first: String
        let last: String
        let minutes: Int
        let plays: Int
        var id: String { first }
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

    /// Days in a row with music.
    struct Streak: Equatable {
        var current = 0
        var longest = 0
    }

    let period: StatsPeriod
    let totalMinutes: Int
    /// The same number of days before. Nil when there is no before.
    let previousMinutes: Int?
    let playCount: Int
    /// Days that the averages are divided by.
    let dayCount: Int
    let step: Step
    /// Without gaps, from old to new.
    let buckets: [Bucket]
    /// Minutes for each hour of the day, from 0 to 23. A song belongs to the hour in which it began.
    let hours: [Int]
    /// Does not depend on the period.
    let streak: Streak
    let topTracks: [TopTrack]
    let topArtists: [TopArtist]

    var isEmpty: Bool { playCount == 0 }
    /// More than zero means more than before.
    var change: Int? { previousMinutes.map { totalMinutes - $0 } }
    var averageMinutes: Int { Int((Double(totalMinutes) / Double(max(1, dayCount))).rounded()) }
    /// 0 means less than one a day.
    var playsPerDay: Int { Int((Double(playCount) / Double(max(1, dayCount))).rounded()) }

    /// Part of all plays, from 0 to 1.
    func share(of track: TopTrack) -> Double { Double(track.plays) / Double(max(1, playCount)) }

    /// Part of the listening time. A joint song counts for each of its artists, so the sum may exceed the total.
    func share(of artist: TopArtist) -> Double {
        Double(artist.minutes) / Double(max(1, totalMinutes, topArtists.reduce(0) { $0 + $1.minutes }))
    }

    // MARK: - Counting

    /// - Parameter days: Without gaps, from old to new.
    static func buckets(_ days: [Day], by step: Step) -> [Bucket] {
        var groups: [ArraySlice<Day>] = []
        switch step {
        case .day:
            groups = days.indices.map { days[$0...$0] }
        case .week:
            // Seven days up to today each. Only the oldest one may be shorter.
            var end = days.endIndex
            while end > 0 {
                groups.insert(days[max(0, end - 7)..<end], at: 0)
                end -= 7
            }
        case .month:
            var start = 0
            for index in days.indices where index + 1 == days.endIndex || days[index + 1].date.prefix(7) != days[index].date.prefix(7) {
                groups.append(days[start...index])
                start = index + 1
            }
        }
        return groups.compactMap { group in
            guard let first = group.first, let last = group.last else { return nil }
            return Bucket(
                first: first.date, last: last.date,
                minutes: Int((group.reduce(0) { $0 + $1.seconds } / 60).rounded()), plays: group.reduce(0) { $0 + $1.plays }
            )
        }
    }

    /// Today may still be silent, the row only breaks tomorrow.
    /// - Parameters:
    ///   - days: Numbers of the days with music, each one once, from new to old.
    ///   - today: Number of this day.
    static func streak(_ days: [Int], today: Int) -> Streak {
        var result = Streak()
        var length = 0
        var isCurrent = days.first.map { $0 >= today - 1 } ?? false
        for (place, day) in days.enumerated() {
            if place > 0, days[place - 1] - day != 1 {
                length = 0
                isCurrent = false
            }
            length += 1
            if isCurrent { result.current = length }
            result.longest = max(result.longest, length)
        }
        return result
    }
}
