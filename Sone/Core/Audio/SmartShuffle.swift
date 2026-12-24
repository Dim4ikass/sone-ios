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
        let statistics = try await LibraryDatabase.shared.playStatistics(tracks.map(\.id))
        return await Task.detached(priority: .userInitiated) { () -> [Int] in
            let items = statistics.enumerated().map { position, entry in
                Item(
                    position: position,
                    plays: entry.plays,
                    lastPlayed: entry.lastPlayed,
                    // Unknown artists are not the same artist.
                    artist: primaryArtist(of: entry.artist) ?? "\u{1}\(position)"
                )
            }
            return arrange(items, first: first, now: Int64(Date().timeIntervalSince1970))
        }.value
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

        var left: [String: Int] = [:]
        for item in items { left[item.artist, default: 0] += 1 }

        while !items.isEmpty {
            // An artist with more than half of the remaining tracks has to come now. Otherwise the
            // list would end with a row of their tracks.
            let half = items.count / 2
            let crowded = left.first { $0.value > half && $0.key != lastArtist }?.key
            let index = items.firstIndex { item in
                if let crowded { return item.artist == crowded }
                return item.artist != lastArtist
            }
            let item = items.remove(at: index ?? 0)
            left[item.artist, default: 1] -= 1
            order.append(item.position)
            lastArtist = item.artist
        }
        return order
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
