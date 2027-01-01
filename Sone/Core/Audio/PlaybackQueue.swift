import Foundation

enum ShuffleMode: String, Codable {
    case off
    case normal
    /// Tracks that were played least and longest ago come first, see `SmartShuffle`.
    case smart

    /// Order of the button, the same as on Windows.
    var next: ShuffleMode {
        switch self {
        case .off: return .normal
        case .normal: return .smart
        case .smart: return .off
        }
    }
}

enum RepeatMode: String, Codable {
    case off
    case all
    case one

    var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }
}

/// The list the user started, its playing order and the place of the current track.
struct PlaybackQueue {
    private(set) var shuffle = ShuffleMode.off
    var repeatMode = RepeatMode.off

    /// Tracks in their original order.
    private(set) var list: [Track] = []
    private(set) var isMix = false
    /// Playing order as positions in `list`. Shuffling changes only this, so it can be undone.
    private var order: [Int] = [] {
        didSet { layoutID = UUID() }
    }
    /// Only list/order edits invalidate the serialized entries. A new playhead and better covers do not.
    private(set) var layoutID = UUID()
    /// Place of the current track in the playing order.
    private(set) var index = 0
    /// Changes with the list and with the current track. A late answer for an older queue can be recognized.
    private(set) var revision = 0
    /// True when the current track lies before the one that played last. For the direction of the animation.
    private(set) var isSteppingBack = false

    init() {}

    /// A queue of an earlier launch, see `PlaybackMemory`.
    /// - Parameters:
    ///   - positions: Playing order, holds every position of `list` once.
    ///   - current: Position in `list`.
    init(list: [Track], positions: [Int], current: Int, shuffle: ShuffleMode, repeatMode: RepeatMode) {
        self.list = list
        order = positions
        index = positions.firstIndex(of: current) ?? 0
        self.shuffle = shuffle
        self.repeatMode = repeatMode
    }

    /// The playing order as positions in `list`.
    var positions: [Int] { order }

    /// All tracks as they play one after another. `index` points into this list.
    var playingOrder: [Track] { order.map { list[$0] } }

    var current: Track? { order.isEmpty ? nil : self[index] }

    /// Position of the current track in `list`.
    var currentPosition: Int? { order.isEmpty ? nil : order[index] }

    /// The track at a place of the playing order.
    subscript(index: Int) -> Track { list[order[index]] }

    /// Place of the track that plays when the current one ends. Nil at the end of the queue.
    var following: Int? {
        guard !order.isEmpty else { return nil }
        return repeatMode == .one ? index : skipTarget
    }

    /// Place of the track behind the "next" button. Repeating one track does not lock the user in.
    var skipTarget: Int? {
        if index + 1 < order.count { return index + 1 }
        return repeatMode == .off || order.isEmpty ? nil : 0
    }

    /// Both swipe targets first, then the remaining forward skips. Never walk the entire queue.
    var neighbors: [Track] {
        guard let current else { return [] }
        var seen = Set([current.id])
        return [1, -1, 2, 3, 4, 5, 6, 7, 8].compactMap { distance in
            guard distance < order.count else { return nil }
            var target = index + distance
            if target >= order.count, repeatMode != .off { target -= order.count }
            guard order.indices.contains(target), seen.insert(self[target].id).inserted else { return nil }
            return self[target]
        }
    }

    // MARK: - Changes

    /// Starts a new list. Shuffle and repeat stay as the user has set them.
    mutating func start(_ tracks: [Track], at position: Int, isMix: Bool = false) {
        self.isMix = isMix
        list = tracks
        order = Array(tracks.indices)
        index = tracks.indices.contains(position) ? position : 0
        revision += 1
        isSteppingBack = false
        // The smart order needs the database. An ordinary one is better than nothing until then.
        if shuffle != .off { mixOrder() }
    }

    mutating func move(to index: Int, isBack: Bool = false) {
        guard order.indices.contains(index) else { return }
        self.index = index
        isSteppingBack = isBack
        revision += 1
    }

    /// Goes to a track that is known to be in the queue. Nothing happens if it is not.
    mutating func select(_ id: Track.ID) {
        if let place = order.firstIndex(where: { list[$0].id == id }) { move(to: place) }
    }

    mutating func setShuffle(_ mode: ShuffleMode) {
        let wasOff = shuffle == .off
        shuffle = mode
        if mode == .off {
            index = currentPosition ?? 0
            order = Array(list.indices)
        } else if wasOff || mode == .normal {
            mixOrder()
        }
    }

    /// `order` holds every position of `list` once.
    mutating func apply(_ order: [Int]) {
        guard order.count == list.count, let position = currentPosition else { return }
        self.order = order
        index = order.firstIndex(of: position) ?? 0
    }

    /// Manual edits supersede a pending shuffle. Skips keep their history and shuffle only what remains.
    mutating func applySmartOrder(_ order: [Int], layout: UUID, revision: Int) -> Bool {
        guard shuffle == .smart, layout == layoutID, order.count == list.count, !order.isEmpty else { return false }
        if revision == self.revision {
            apply(order)
        } else {
            let played = Set(self.order.prefix(index + 1))
            self.order.replaceSubrange((index + 1)..., with: order.filter { !played.contains($0) })
        }
        return true
    }

    mutating func remove(_ id: Track.ID) {
        guard let position = currentPosition else { return }
        let kept = list.indices.filter { list[$0].id != id }
        guard kept.count < list.count else { return }
        let renumbered = Dictionary(uniqueKeysWithValues: kept.enumerated().map { ($1, $0) })
        list = kept.map { list[$0] }
        order = order.compactMap { renumbered[$0] }
        index = renumbered[position].flatMap { order.firstIndex(of: $0) } ?? 0
        revision += 1
    }

    /// Changes the playing order as `List` tells it. Without shuffle this is the order of the list itself.
    mutating func move(from places: IndexSet, to target: Int) {
        guard let position = currentPosition, places.allSatisfy(order.indices.contains), (0...order.count).contains(target)
        else { return }
        let moved = places.map { order[$0] }
        let start = target - places.filter { $0 < target }.count
        order = order.indices.filter { !places.contains($0) }.map { order[$0] }
        order.insert(contentsOf: moved, at: start)
        index = order.firstIndex(of: position) ?? 0
        if shuffle == .off {
            list = order.map { list[$0] }
            order = Array(list.indices)
        }
        revision += 1
    }

    /// Only the current track stays.
    mutating func removeOthers() {
        guard let current else { return }
        list = [current]
        order = [0]
        index = 0
        revision += 1
    }

    /// The track plays after the current one. Shuffle does not matter.
    mutating func insertNext(_ track: Track) {
        guard current?.id != track.id else { return }
        remove(track.id)
        guard let position = currentPosition else { return start([track], at: 0) }
        // Next to the current track in the original order too, for the time when shuffle is switched off.
        list.insert(track, at: position + 1)
        order = order.map { $0 > position ? $0 + 1 : $0 }
        order.insert(position + 1, at: index + 1)
        revision += 1
    }

    /// The track plays after all others.
    mutating func append(_ track: Track) {
        guard current?.id != track.id else { return }
        remove(track.id)
        guard !order.isEmpty else { return start([track], at: 0) }
        list.append(track)
        order.append(list.count - 1)
        revision += 1
    }

    /// Covers that were found while the tracks were in the queue.
    mutating func show(covers: [Track.ID: String]) {
        for index in list.indices {
            if let address = covers[list[index].id] { list[index].coverURL = address }
        }
    }

    mutating func clear() {
        isMix = false
        list = []
        order = []
        index = 0
        revision += 1
    }

    /// The current track first, all others behind it at random.
    private mutating func mixOrder() {
        guard let position = currentPosition else { return }
        order = [position] + list.indices.filter { $0 != position }.shuffled()
        index = 0
    }
}
