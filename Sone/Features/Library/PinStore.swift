import Combine
import Foundation

/// A playlist, an album or an artist at the top of the library.
struct Pin: Identifiable, Hashable, Codable {
    enum Kind: String, Codable {
        case playlist, album, artist
    }

    let kind: Kind
    /// The ID of the playlist, album or artist. Albums and artists are named by their tags, so it stays the same.
    let key: String
    let title: String
    /// The artist of an album.
    var subtitle = ""

    var id: String { kind.rawValue + "\n" + key }

    func belongs(to data: LibrarySnapshot, subscriptions: [Subscription]) -> Bool {
        switch kind {
        case .playlist: return data.playlists.contains { $0.id == key }
        case .album: return data.likedAlbums[key] != nil
        case .artist: return subscriptions.contains { $0.key == key }
        }
    }

    /// Only this decides whether two pins mean the same thing, a playlist may get another title.
    static func == (left: Pin, right: Pin) -> Bool { left.id == right.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

extension Pin {
    init(_ list: LibraryPlaylist) { self.init(kind: .playlist, key: list.id, title: list.title) }
    init(_ album: LibraryAlbum) { self.init(kind: .album, key: album.id, title: album.title, subtitle: album.artist) }
    init(_ artist: LibraryArtist) { self.init(kind: .artist, key: artist.id, title: artist.name) }
}

/// What is pinned, in the order in which it was pinned. It belongs to this device and is not part of a backup.
@MainActor
final class PinStore: ObservableObject {
    enum Outcome {
        case pinned, unpinned
        /// All places are taken.
        case full
    }

    static let limit = 4
    private static let storageKey = "library.pins"

    @Published private(set) var pins: [Pin] {
        didSet { defaults.set(try? JSONEncoder().encode(pins), forKey: Self.storageKey) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.data(forKey: Self.storageKey).flatMap { try? JSONDecoder().decode([Pin].self, from: $0) }
        var seen = Set<String>()
        pins = Array((stored ?? []).filter { seen.insert($0.id).inserted }.prefix(Self.limit))
    }

    func contains(_ pin: Pin) -> Bool { pins.contains(pin) }

    func move(_ source: IndexSet, to target: Int) { pins = Self.moving(pins, from: source, to: target) }

    nonisolated static func moving<Item>(_ items: [Item], from source: IndexSet, to target: Int) -> [Item] {
        let indices = source.filter(items.indices.contains)
        var rest = items.indices.filter { !source.contains($0) }.map { items[$0] }
        let place = max(0, target - indices.filter { $0 < target }.count)
        rest.insert(contentsOf: indices.map { items[$0] }, at: min(place, rest.count))
        return rest
    }

    func toggle(_ pin: Pin, data: LibrarySnapshot, subscriptions: [Subscription]) -> Outcome {
        if let index = pins.firstIndex(of: pin) {
            pins.remove(at: index)
            return .unpinned
        }
        guard pin.belongs(to: data, subscriptions: subscriptions) else { return .full }
        // Old pins are hidden until explicitly followed/liked. Do not let them reserve all slots.
        if pins.count >= Self.limit {
            let visible = pins.filter { $0.belongs(to: data, subscriptions: subscriptions) }
            guard visible.count < Self.limit else { return .full }
            pins = visible
        }
        pins.append(pin)
        return .pinned
    }

    /// A deleted playlist must not hold a place.
    func keep(playlists: Set<String>) {
        let left = pins.filter { $0.kind != .playlist || playlists.contains($0.key) }
        if left.count != pins.count { pins = left }
    }

    func reset() { pins = [] }
}
