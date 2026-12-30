import Combine
import Foundation

/// One local display preference per stable playlist ID, shared by Classic and Studio.
/// The order stored in the playlist itself is untouched.
@MainActor
final class PlaylistOrders: ObservableObject {
    private static let key = "library.playlistOrders"
    private let defaults: UserDefaults
    @Published private var saved: [String: String]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        saved = defaults.dictionary(forKey: Self.key) as? [String: String] ?? [:]
    }

    subscript(playlist id: String) -> ListOrder {
        get { saved[id].flatMap(ListOrder.init(rawValue:)) ?? .original }
        set {
            let value = newValue == .original ? nil : newValue.rawValue
            guard saved[id] != value else { return }
            saved[id] = value
            defaults.set(saved, forKey: Self.key)
        }
    }

    func reset() {
        saved = [:]
        defaults.removeObject(forKey: Self.key)
    }
}

/// How a list of the library is sorted.
enum ListOrder: String, CaseIterable, Identifiable {
    /// As the user, or the source of the playlist, has arranged it.
    case original
    case newest, oldest, title, artist

    var id: String { rawValue }

    var titleKey: L10nKey {
        switch self {
        case .original: return .originalOrder
        case .newest: return .newest
        case .oldest: return .oldest
        case .title: return .sortTitle
        case .artist: return .sortArtist
        }
    }

    /// Sorts a list and keeps what contains every word of the text.
    /// - Parameters:
    ///   - age: Grows from new to old. Without it, the list itself goes from new to old.
    ///   - names: Title and artist of an entry.
    func arrange<Item>(
        _ items: [Item], matching text: String, age: ((Item) -> Int64)? = nil,
        names: (Item) -> (title: String, artist: String)
    ) -> [Item] {
        let words = SongText.words(text)
        let found = words.isEmpty ? items : items.filter { item in
            let names = names(item)
            let line = SongText.words("\(names.artist) \(names.title)").joined(separator: " ")
            return words.allSatisfy(line.contains)
        }
        switch self {
        case .original:
            return found
        case .newest:
            guard let age else { return found }
            return Self.sorted(found, by: age) { $0 < $1 }
        case .oldest:
            guard let age else { return found.reversed() }
            return Self.sorted(found, by: age) { $0 > $1 }
        case .title:
            return Self.sorted(found, by: { names($0).title }) { Self.compare($0, $1) == .orderedAscending }
        case .artist:
            return Self.sorted(found, by: { names($0) }) { left, right in
                let artists = Self.compare(left.artist, right.artist)
                return (artists == .orderedSame ? Self.compare(left.title, right.title) : artists) == .orderedAscending
            }
        }
    }

    /// Equal entries keep their order.
    private static func sorted<Item, Key>(
        _ items: [Item], by key: (Item) -> Key, _ isBefore: (Key, Key) -> Bool
    ) -> [Item] {
        items.enumerated().map { (index: $0.offset, key: key($0.element), item: $0.element) }.sorted { left, right in
            if isBefore(left.key, right.key) { return true }
            return !isBefore(right.key, left.key) && left.index < right.index
        }.map(\.item)
    }

    private static func compare(_ left: String, _ right: String) -> ComparisonResult {
        left.compare(right, options: [.caseInsensitive, .diacriticInsensitive, .numeric])
    }
}

extension LibraryStore {
    /// Songs of a list. Those that exist only on the computer of a backup have a name as well.
    func arrange(
        _ ids: [String], by order: ListOrder, matching text: String, age: ((String) -> Int64)? = nil
    ) -> [String] {
        order.arrange(ids, matching: text, age: age) { id in
            let item = data.items[id]
            return (item?.title ?? "", item?.artist ?? "")
        }
    }
}
