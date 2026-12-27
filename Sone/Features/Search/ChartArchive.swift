import Foundation

/// A rolling summary of the daily country charts this device actually loaded.
/// Only public catalog metadata is cached, never library identifiers or listening history.
struct ChartArchive: Codable {
    enum Period: Int, CaseIterable {
        case current = 1, week = 7, month = 30, year = 365
        var title: L10nKey {
            switch self {
            case .current: return .chartNow
            case .week: return .statsWeek
            case .month: return .statsMonth
            case .year: return .chartYear
            }
        }
    }

    private var days: [Int: [Int64]] = [:]
    private var catalog: [Int64: DeezerSong] = [:]

    mutating func record(_ songs: [DeezerSong], day: Int) {
        guard !songs.isEmpty else { return }
        var seen = Set<Int64>()
        let top = songs.prefix(100).filter { seen.insert($0.id).inserted }
        days[day] = top.map(\.id)
        for song in top { catalog[song.id] = song }
        days = days.filter { $0.key > day - 365 && $0.key <= day }
        let retained = Set(days.values.joined())
        catalog = catalog.filter { retained.contains($0.key) }
    }

    func ranking(_ period: Period, day: Int) -> (songs: [DeezerSong], count: Int) {
        let dates = days.keys.filter { $0 > day - period.rawValue && $0 <= day }.sorted(by: >)
        var points = [Int64: Int]()
        var priority = [Int64: Int]()
        for date in dates {
            for (position, id) in (days[date] ?? []).enumerated() {
                if priority[id] == nil { priority[id] = priority.count }
                points[id, default: 0] += 100 - position
            }
        }
        let ids = points.keys.sorted { a, b in
            let x = points[a] ?? 0, y = points[b] ?? 0
            return x == y ? (priority[a] ?? 0) < (priority[b] ?? 0) : x > y
        }
        return (ids.prefix(100).compactMap { catalog[$0] }, dates.count)
    }
}

actor ChartHistory {
    static let shared = ChartHistory()

    func ranking(country: ChartCountry, period: ChartArchive.Period, update: [DeezerSong] = [])
        -> (songs: [DeezerSong], count: Int) {
        let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        let url = root?.appendingPathComponent("sone-chart-\(country.playlist.id).json")
        let day = Int(Date().timeIntervalSince1970 / 86400)
        var history = ChartArchive()
        if let url, let data = try? Data(contentsOf: url),
           let cached = try? JSONDecoder().decode(ChartArchive.self, from: data) {
            history = cached
        }
        if !update.isEmpty {
            history.record(update, day: day)
            if let url { try? JSONEncoder().encode(history).write(to: url, options: .atomic) }
        }
        return history.ranking(period, day: day)
    }
}
