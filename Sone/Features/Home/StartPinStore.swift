import Combine
import Foundation

/// Something at the top of the start screen: a playlist, a radio station or the favorites.
struct StartPin: Identifiable, Codable, Equatable {
    enum Target: Codable, Equatable {
        case favorites
        /// The ID of the playlist.
        case playlist(String)
        /// Whole, because a station is not kept anywhere else unless it is a favorite.
        case station(RadioStation)
    }

    let target: Target

    init(_ target: Target) { self.target = target }

    var id: String {
        switch target {
        case .favorites: return "favorites"
        case .playlist(let id): return "playlist\n" + id
        case .station(let station): return "station\n" + station.id
        }
    }

    /// A station may get another logo or address and is still the same one.
    static func == (left: StartPin, right: StartPin) -> Bool { left.id == right.id }

    var playlistID: String? {
        if case .playlist(let id) = target { return id }
        return nil
    }
}

/// The tiles of the start screen: what is pinned first, in the order of pinning, then what is played most often. The
/// pins are not in the library, so a backup neither contains nor changes them.
@MainActor
final class StartPinStore: ObservableObject {
    struct Tile: Identifiable, Equatable {
        let pin: StartPin
        let isPinned: Bool

        var id: String { pin.id }
    }

    /// Places on the start screen, three rows with two of them.
    nonisolated static let limit = 6
    private static let storageKey = "start.pins"

    @Published private(set) var pins: [StartPin] {
        didSet { defaults.set(try? JSONEncoder().encode(pins), forKey: Self.storageKey) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.data(forKey: Self.storageKey).flatMap { try? JSONDecoder().decode([StartPin].self, from: $0) }
        pins = Self.distinct(stored ?? [])
    }

    func contains(_ pin: StartPin) -> Bool { pins.contains(pin) }

    nonisolated static func distinct(_ items: [StartPin]) -> [StartPin] {
        var seen = Set<String>()
        return Array(items.filter { seen.insert($0.id).inserted }.prefix(limit))
    }

    func move(_ source: IndexSet, to target: Int) { pins = PinStore.moving(pins, from: source, to: target) }

    func toggle(_ pin: StartPin) -> PinStore.Outcome {
        if let index = pins.firstIndex(of: pin) {
            pins.remove(at: index)
            return .unpinned
        }
        guard pins.count < Self.limit else { return .full }
        pins.append(pin)
        return .pinned
    }

    /// - Parameters:
    ///   - played: IDs of playlists, the most played first.
    ///   - all: IDs of all playlists. They fill the places that are left, and a pin of any other one is not shown.
    nonisolated static func tiles(pins: [StartPin], played: [String], all: [String]) -> [Tile] {
        let known = Set(all)
        let pinned = distinct(pins.filter { $0.playlistID.map(known.contains) ?? true })
        var used = Set(pinned.compactMap(\.playlistID))
        var tiles = pinned.prefix(limit).map { Tile(pin: $0, isPinned: true) }
        guard tiles.count < limit else { return tiles }
        for ids in [played, all] {
            for id in ids where known.contains(id) && used.insert(id).inserted {
                tiles.append(Tile(pin: StartPin(.playlist(id)), isPinned: false))
                if tiles.count == limit { return tiles }
            }
        }
        return tiles
    }

    /// A deleted playlist must not hold a place.
    func keep(playlists: Set<String>) {
        let left = pins.filter { $0.playlistID.map(playlists.contains) ?? true }
        if left.count != pins.count { pins = left }
    }

    /// The pins of the profile, see `SyncService`.
    func show(_ pins: [StartPin]) { self.pins = Self.distinct(pins) }

    func reset() { pins = [] }
}
