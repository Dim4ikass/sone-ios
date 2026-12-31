import Foundation

/// A queue revision may keep the same number when a smart shuffle replaces the order.
struct StudioQueueKey: Equatable {
    let revision: Int
    let current: Int
    let layout: UUID
    let id: String?

    init(_ queue: PlaybackQueue) {
        revision = queue.revision
        current = queue.index
        layout = queue.layoutID
        id = queue.current?.id
    }
}

struct StudioQueuePlan {
    struct Entry: Identifiable {
        struct ID: Hashable {
            let track: String
            let occurrence: Int
        }
        let id: ID
        let place: Int
        let track: Track
        let copies: Int
        let removable: Bool

        /// Artwork and the playhead can change without altering the row order.
        func refreshed(in queue: PlaybackQueue) -> Entry {
            guard queue.positions.indices.contains(place), queue[place].id == track.id else { return self }
            return Entry(id: id, place: place, track: queue[place], copies: copies, removable: track.id != queue.current?.id)
        }

        func canRemove(from queue: PlaybackQueue, key: StudioQueueKey) -> Bool {
            guard removable, key == StudioQueueKey(queue), queue.positions.indices.contains(place) else { return false }
            return queue[place].id == track.id && track.id != queue.current?.id
        }
    }

    let key: StudioQueueKey
    let upcoming: [Entry]

    init(_ queue: PlaybackQueue) {
        key = StudioQueueKey(queue)
        upcoming = Self.entries(in: queue, from: queue.index + 1)
    }

    /// Studio lists upcoming tracks. The full queue also includes the current entry and its history.
    static func entries(in queue: PlaybackQueue, from start: Int) -> [Entry] {
        let active = queue.current?.id
        var totals: [String: Int] = [:]
        for track in queue.list {
            if Task.isCancelled { return [] }
            totals[track.id, default: 0] += 1
        }
        var seen: [String: Int] = [:]
        var result: [Entry] = []
        if start < queue.list.count {
            result.reserveCapacity(queue.list.count - start)
            for place in start..<queue.list.count {
                if Task.isCancelled { break }
                let song = queue[place]
                let number = seen[song.id, default: 0]
                seen[song.id] = number + 1
                result.append(Entry(id: Entry.ID(track: song.id, occurrence: number),
                                    place: place, track: song, copies: totals[song.id] ?? 1,
                                    removable: song.id != active))
            }
        }
        return result
    }

    func move(_ source: IndexSet, to target: Int, in queue: PlaybackQueue) -> (IndexSet, Int)? {
        guard key == StudioQueueKey(queue), !source.isEmpty, (0...upcoming.count).contains(target),
              source.allSatisfy(upcoming.indices.contains) else { return nil }
        return (IndexSet(source.map { upcoming[$0].place }), target + key.current + 1)
    }

    func canRemove(_ row: Entry, from queue: PlaybackQueue) -> Bool {
        row.canRemove(from: queue, key: key)
    }
}
