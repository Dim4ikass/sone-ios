import Foundation

/// Smart shuffle: what was played least and longest ago comes first.
/// The same rules as in Sone for Windows 1.0.0, see `shuffle.rs` there.
enum SmartShuffle {
    struct Item {
        /// Position in the list that was asked about.
        let position: Int
        let plays: Int
        /// Unix time in seconds.
        let lastPlayed: Int64?
        let artist: String
    }

    /// Positions of `tracks` in playing order. `first` is the position of the track that plays now.
    static func order(of tracks: [Track], first: Int?) async throws -> [Int] {
        try Task.checkCancellation()
        let statistics = try await LibraryDatabase.shared.playStatistics(tracks.map(\.id))
        try Task.checkCancellation()
        // Keep this work on the nonisolated async executor and inherit cancellation.
        var items: [Item] = []
        items.reserveCapacity(statistics.count)
        for (position, entry) in statistics.enumerated() {
            if position.isMultiple(of: 256) { try Task.checkCancellation() }
            let artist = primaryArtist(of: entry.artist) ?? "\u{1}\(position)"
            items.append(Item(position: position, plays: entry.plays, lastPlayed: entry.lastPlayed, artist: artist))
        }
        let result = arrange(items, first: first, now: Int64(Date().timeIntervalSince1970))
        try Task.checkCancellation()
        return result
    }

    /// Tracks with the same weight are mixed at random. The steps get wider with the count, so
    /// that a well-played list does not end up in a fixed order.
    static func weight(plays: Int, lastPlayed: Int64?, now: Int64) -> (plays: Int, age: Int) {
        let count = max(0, plays)
        let steps = count <= 2 ? count : binaryLogarithm(count - 1) + 2
        guard let lastPlayed else { return (steps, 0) }
        switch (now - lastPlayed) / 86_400 {
        case 91...: return (steps, 0)
        case 31...90: return (steps, 1)
        case 8...30: return (steps, 2)
        case 2...7: return (steps, 3)
        default: return (steps, 4)
        }
    }

    static func arrange(_ source: [Item], first: Int?, now: Int64) -> [Int] {
        var items = source
        var order: [Int] = []
        order.reserveCapacity(items.count)
        var lastArtist = ""
        if let index = items.firstIndex(where: { $0.position == first }) {
            let item = items.remove(at: index)
            order.append(item.position)
            lastArtist = item.artist
        }

        items.shuffle()
        items = items
            .map { (item: $0, weight: weight(plays: $0.plays, lastPlayed: $0.lastPlayed, now: now)) }
            .sorted { $0.weight < $1.weight }
            .map(\.item)

        guard !items.isEmpty else { return order }
        var ranks = [String: [Int]]()
        for i in items.indices.reversed() { ranks[items[i].artist, default: []].append(i) }
        var artists = Candidates(count: items.count)
        var held = lastArtist
        for (artist, slots) in ranks where artist != held {
            if let next = slots.last { artists.update(next, count: slots.count) }
        }
        for remaining in (1...items.count).reversed() {
            if remaining.isMultiple(of: 256), Task.isCancelled { return [] }
            // Hold the previous artist back for one turn unless no alternative remains.
            let winner = artists.best
            let rank = winner.count > remaining / 2 ? winner.largest : winner.earliest
            let artist = rank == Int.max ? held : items[rank].artist
            guard let i = ranks[artist]?.popLast() else { return source.map(\.position) }
            order.append(items[i].position)
            if rank != Int.max { artists.update(i, count: 0) }
            if held != artist, let slots = ranks[held], let next = slots.last {
                artists.update(next, count: slots.count)
            }
            held = artist
        }
        return order
    }

    /// Only the first eligible rank of each artist is live. A tournament keeps
    /// both the best rank and the majority candidate in O(log n) per change.
    private struct Candidates {
        struct Winner {
            var earliest = Int.max
            var largest = Int.max
            var count = 0
        }

        private let base: Int
        private var tree: [Winner]
        var best: Winner { tree[1] }

        init(count: Int) {
            base = count
            tree = Array(repeating: Winner(), count: count * 2)
        }

        mutating func update(_ rank: Int, count: Int) {
            var index = base + rank
            tree[index] = count == 0 ? Winner() : Winner(earliest: rank, largest: rank, count: count)
            while index > 1 {
                index /= 2
                let a = tree[2 * index], b = tree[2 * index + 1]
                var winner = a.count > b.count ? a : b
                winner.earliest = min(a.earliest, b.earliest)
                tree[index] = winner
            }
        }
    }

    private static func binaryLogarithm(_ value: Int) -> Int {
        Int.bitWidth - 1 - value.leadingZeroBitCount
    }

    // MARK: - Artists

    /// Well-known names with a comma of their own.
    private static let namesWithComma: Set<String> = [
        "blood, sweat & tears", "crosby, stills & nash", "crosby, stills, nash & young", "earth, wind & fire",
        "emerson, lake & palmer", "now, now", "peter, paul & mary", "peter, paul and mary", "tyler, the creator"
    ]
    private static let guestMarks: Set<String> = ["feat.", "feat", "ft.", "ft", "featuring"]

    /// The first artist of a credit such as "A, B feat. C", in lower case.
    static func primaryArtist(of credit: String) -> String? {
        let words = credit.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        let guest = words.indices.dropFirst().first { index in
            guestMarks.contains(String(words[index].drop { $0 == "(" || $0 == "[" }))
        }
        let names = words[..<(guest ?? words.count)].joined(separator: " ").components(separatedBy: ", ")

        for start in names.indices {
            let ends = (start + 1...names.count).reversed()
            let whole = ends.map { names[start..<$0].joined(separator: ", ") }.first(where: namesWithComma.contains)
            let name = (whole ?? names[start]).trimmingCharacters(in: CharacterSet(charactersIn: ", "))
            if !name.isEmpty { return name }
        }
        return nil
    }
}
