import Foundation

/// A queue revision may keep the same number when a smart shuffle replaces the order.
struct StudioQueueKey: Equatable {
    let revision: Int
    let current: Int
    let order: [Int]
    let id: String?

    init(_ queue: PlaybackQueue) {
        revision = queue.revision
        current = queue.index
        order = queue.positions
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
    }

    let key: StudioQueueKey
    let upcoming: [Entry]

    init(_ queue: PlaybackQueue) {
        key = StudioQueueKey(queue)
        let active = queue.current?.id
        let start = queue.index + 1
        var totals: [String: Int] = [:]
        for track in queue.list { totals[track.id, default: 0] += 1 }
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
        upcoming = result
    }

    func move(_ source: IndexSet, to target: Int, in queue: PlaybackQueue) -> (IndexSet, Int)? {
        guard key == StudioQueueKey(queue), !source.isEmpty, (0...upcoming.count).contains(target),
              source.allSatisfy(upcoming.indices.contains) else { return nil }
        return (IndexSet(source.map { upcoming[$0].place }), target + key.current + 1)
    }

    func canRemove(_ row: Entry, from queue: PlaybackQueue) -> Bool {
        guard row.removable, key == StudioQueueKey(queue), queue.positions.indices.contains(row.place),
              queue[row.place].id == row.track.id, row.track.id != queue.current?.id else { return false }
        return true
    }
}
