import Combine
import Foundation

/// A row on the start page of the library.
enum LibraryCategory: String, CaseIterable, Identifiable, Codable {
    case favorites, playlists, artists, albums, songs, downloaded, radio

    var id: String { rawValue }

    var titleKey: L10nKey {
        switch self {
        case .favorites: return .favorites
        case .playlists: return .playlists
        case .artists: return .categoryArtists
        case .albums: return .categoryAlbums
        case .songs: return .categorySongs
        case .downloaded: return .categoryDownloaded
        case .radio: return .radio
        }
    }

    var symbolName: String {
        switch self {
        case .favorites: return "heart"
        case .playlists: return "music.note.list"
        case .artists: return "music.mic"
        case .albums: return "square.stack"
        case .songs: return "music.note"
        case .downloaded: return "arrow.down.circle"
        case .radio: return "antenna.radiowaves.left.and.right"
        }
    }
}

/// Which categories the library shows, and in which order.
@MainActor
final class LibraryLayoutStore: ObservableObject {
    struct Entry: Identifiable, Equatable, Codable {
        let category: LibraryCategory
        var isVisible: Bool
        var id: String { category.id }
    }

    private static let storageKey = "library.layout"
    static let standard = LibraryCategory.allCases.map { Entry(category: $0, isVisible: true) }

    /// All categories, the hidden ones too.
    @Published private(set) var entries: [Entry] {
        didSet { save() }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        entries = Self.restore(defaults.array(forKey: Self.storageKey) as? [[String: String]] ?? [])
    }

    /// Fits `onMove` of a list.
    func move(from source: IndexSet, to destination: Int) {
        let moving = source.filter(entries.indices.contains).map { entries[$0] }
        let place = max(0, destination - source.filter { $0 < destination }.count)
        var rest = entries.filter { entry in !moving.contains { $0.id == entry.id } }
        rest.insert(contentsOf: moving, at: min(place, rest.count))
        entries = rest
    }

    func setVisible(_ isVisible: Bool, _ category: LibraryCategory) {
        guard let index = entries.firstIndex(where: { $0.category == category }) else { return }
        entries[index].isVisible = isVisible
    }

    func reset() { entries = Self.standard }

    /// Categories that a newer version brings go to the end, unknown ones are dropped.
    static func restore(_ stored: [[String: String]]) -> [Entry] {
        var entries: [Entry] = []
        for item in stored {
            guard let category = item["id"].flatMap(LibraryCategory.init(rawValue:)),
                  !entries.contains(where: { $0.category == category }) else { continue }
            entries.append(Entry(category: category, isVisible: item["visible"] != "0"))
        }
        return entries + standard.filter { entry in !entries.contains { $0.category == entry.category } }
    }

    private func save() {
        defaults.set(entries.map { ["id": $0.category.rawValue, "visible": $0.isVisible ? "1" : "0"] }, forKey: Self.storageKey)
    }
}
