import Foundation

/// One line of the diagnostic log.
struct LogEntry: Codable, Equatable {
    enum Level: String, Codable {
        case info, warning, error
    }

    enum Module: String, Codable {
        case player, radio, network, repair, imports, backup, cache, sync
    }

    /// When it happened for the last time.
    var date: Date
    let level: Level
    let module: Module
    let message: String
    /// How often the same thing happened in a row.
    var times = 1

    init(date: Date, level: Level, module: Module, message: String) {
        self.date = date
        self.level = level
        self.module = module
        self.message = message
    }

    fileprivate func isSame(as other: LogEntry) -> Bool {
        level == other.level && module == other.module && message == other.message
    }
}

/// The last entries of the log. A new one pushes out the oldest.
struct LogBuffer: Equatable {
    static let capacity = 300

    private(set) var entries: [LogEntry] = []

    /// A failure that repeats itself is counted, otherwise it would push out what led to it.
    mutating func append(_ entry: LogEntry) {
        if let last = entries.last, last.isSame(as: entry) {
            entries[entries.count - 1].times += 1
            entries[entries.count - 1].date = entry.date
            return
        }
        entries.append(entry)
        cut()
    }

    private mutating func cut() {
        if entries.count > Self.capacity { entries.removeFirst(entries.count - Self.capacity) }
    }
}

extension LogBuffer: Codable {
    private enum CodingKeys: String, CodingKey { case entries }

    init(from decoder: Decoder) throws {
        entries = try decoder.container(keyedBy: CodingKeys.self).decode([LogEntry].self, forKey: .entries)
        cut()
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(entries, forKey: .entries)
    }
}
