import Foundation

/// What was on when the app was closed. It lies in files and settings of this device, not in the library: a backup neither
/// contains nor changes it.
struct PlaybackMemory {
    /// The list with its playing order. Tracks are only named, the library knows the rest.
    struct Queue: Codable, Equatable {
        struct Entry: Codable, Equatable {
            let id: String
            var playlistID: String?
        }

        var list: [Entry] = []
        /// Positions in `list`.
        var order: [Int] = []
        /// Place of the current track in `order`.
        var index = 0
        var shuffle = ShuffleMode.off
        var repeatMode = RepeatMode.off
    }

    /// Constant-time progress saves, even for an entire library in the queue.
    struct Snapshot {
        private(set) var queue: Queue?
        private(set) var layoutID: UUID?

        mutating func update(_ current: PlaybackQueue) -> Queue? {
            if layoutID != current.layoutID || queue == nil {
                layoutID = current.layoutID
                queue = current.memory
            } else {
                guard queue?.index != current.index || queue?.repeatMode != current.repeatMode ||
                        queue?.shuffle != current.shuffle else { return nil }
                queue?.index = current.index
                queue?.repeatMode = current.repeatMode
                queue?.shuffle = current.shuffle
            }
            return queue
        }
    }

    /// Small, because it is written every few seconds.
    struct Place: Codable, Equatable {
        /// Tells whether the queue beside it is the right one.
        var trackID: String?
        /// In seconds.
        var position: TimeInterval = 0
        /// The radio was on. The queue stays behind it.
        var station: RadioStation?
    }

    private static let placeKey = "playback.place"
    private static let timeKey = "playback.savedAt"
    private static let queueFile = URL.applicationSupportDirectory
        .appending(path: "Playback", directoryHint: .isDirectory)
        .appending(path: "queue.json", directoryHint: .notDirectory)

    static func place(in defaults: UserDefaults = .standard) -> Place? {
        defaults.data(forKey: placeKey).flatMap { try? JSONDecoder().decode(Place.self, from: $0) }
    }

    /// - Parameter place: Nil when nothing is on any more.
    static func save(_ place: Place?, in defaults: UserDefaults = .standard) {
        guard let data = place.flatMap({ try? JSONEncoder().encode($0) }) else {
            defaults.removeObject(forKey: placeKey)
            return
        }
        defaults.set(data, forKey: placeKey)
        defaults.set(Date().timeIntervalSince1970, forKey: timeKey)
    }

    /// When the place was written for the last time.
    static func savedAt(in defaults: UserDefaults = .standard) -> Date? {
        (defaults.object(forKey: timeKey) as? Double).map(Date.init(timeIntervalSince1970:))
    }

    static func queue() -> Queue? {
        (try? Data(contentsOf: queueFile)).flatMap { try? JSONDecoder().decode(Queue.self, from: $0) }
    }

    static func save(_ queue: Queue) {
        let folder = queueFile.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(queue).write(to: queueFile, options: .atomic)
    }
}

extension PlaybackQueue {
    var memory: PlaybackMemory.Queue {
        PlaybackMemory.Queue(
            list: list.map { PlaybackMemory.Queue.Entry(id: $0.id, playlistID: $0.playlistID) },
            order: positions, index: index, shuffle: shuffle, repeatMode: repeatMode
        )
    }

    /// The queue as it was. Tracks that are gone are left out, and if the current one is among them, the next one that is
    /// still there takes its place. Nil when nothing is left.
    /// - Parameter tracks: By their IDs.
    init?(_ memory: PlaybackMemory.Queue, tracks: [Track.ID: Track]) {
        let kept = memory.list.indices.filter { tracks[memory.list[$0].id] != nil }
        let renumbered = Dictionary(uniqueKeysWithValues: kept.enumerated().map { ($1, $0) })
        // A damaged order must not lose a track or play one twice.
        var visited = Array(repeating: false, count: memory.list.count)
        let isWhole = memory.order.count == visited.count && memory.order.allSatisfy { index in
            guard visited.indices.contains(index), !visited[index] else { return false }
            visited[index] = true
            return true
        }
        let order = isWhole ? memory.order : Array(memory.list.indices)
        let place = order.indices.contains(memory.index) ? memory.index : 0
        let left = order[min(place, order.count)...] + order[..<min(place, order.count)]
        guard let current = left.first(where: { renumbered[$0] != nil }) else { return nil }
        self.init(
            list: kept.compactMap { position in
                var track = tracks[memory.list[position].id]
                track?.playlistID = memory.list[position].playlistID
                return track
            },
            positions: order.compactMap { renumbered[$0] },
            current: renumbered[current] ?? 0,
            shuffle: memory.shuffle, repeatMode: memory.repeatMode
        )
    }
}
