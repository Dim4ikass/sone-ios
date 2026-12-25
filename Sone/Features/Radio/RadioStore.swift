import Combine
import Foundation

/// The three lists of the radio.
enum RadioSection: String, CaseIterable {
    case russian, german, favorites

    var titleKey: L10nKey {
        switch self {
        case .russian: return .radioRussian
        case .german: return .radioGerman
        case .favorites: return .radioFavorites
        }
    }

    /// Nil for the list that lies on the device.
    var country: String? {
        switch self {
        case .russian: return "RU"
        case .german: return "DE"
        case .favorites: return nil
        }
    }
}

/// What the radio screen shows, and the favorite stations. They are not in the library, so a backup neither contains nor changes them.
@MainActor
final class RadioStore: ObservableObject {
    private static let favoritesKey = "radio.favorites"
    private static let sectionKey = "radio.section"
    /// The order of the most popular stations hardly changes in this time.
    private static let lifetime: TimeInterval = 30 * 60

    @Published var section: RadioSection {
        didSet { defaults.set(section.rawValue, forKey: Self.sectionKey) }
    }
    @Published var query = ""
    @Published private(set) var isLoading = false
    @Published private(set) var hasFailed = false
    /// Newest first.
    @Published private(set) var favorites: [RadioStation]
    @Published private var found: [RadioStation] = []

    private var popular: [RadioSection: (stations: [RadioStation], date: Date)] = [:]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        section = defaults.string(forKey: Self.sectionKey).flatMap(RadioSection.init(rawValue:)) ?? .russian
        favorites = defaults.data(forKey: Self.favoritesKey)
            .flatMap { try? JSONDecoder().decode([RadioStation].self, from: $0) } ?? []
    }

    var stations: [RadioStation] {
        guard section == .favorites else { return found }
        let words = SongText.words(query)
        guard !words.isEmpty else { return favorites }
        return favorites.filter { station in
            let name = SongText.fold(station.name)
            return words.allSatisfy(name.contains)
        }
    }

    // MARK: - Catalog

    /// Call again after every change of the section or of the query. A cancelled call changes nothing.
    func load() async {
        hasFailed = false
        guard let country = section.country else {
            isLoading = false
            return
        }
        let section = self.section
        let name = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty, let known = popular[section], Date().timeIntervalSince(known.date) < Self.lifetime {
            found = known.stations
            isLoading = false
            return
        }
        found = []
        isLoading = true
        // Waits until the user has stopped typing.
        if !name.isEmpty { try? await Task.sleep(for: .milliseconds(350)) }
        guard !Task.isCancelled else { return }
        let result = await Result { try await RadioBrowserService.stations(in: country, named: name) }
        guard !Task.isCancelled else { return }
        isLoading = false
        switch result {
        case .success(let stations):
            found = stations
            if name.isEmpty { popular[section] = (stations, Date()) }
        case .failure:
            hasFailed = true
        }
    }

    // MARK: - Favorites

    func isFavorite(_ station: RadioStation) -> Bool { favorites.contains { $0.id == station.id } }

    func toggleFavorite(_ station: RadioStation) {
        if isFavorite(station) {
            favorites.removeAll { $0.id == station.id }
        } else {
            favorites.insert(station, at: 0)
        }
        save()
    }

    /// The favorites of the profile, see `SyncService`.
    func show(_ favorites: [RadioStation]) {
        self.favorites = favorites
        save()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(favorites), forKey: Self.favoritesKey)
    }

    func reset() {
        favorites = []
        found = []
        popular = [:]
        query = ""
        section = .russian
        defaults.removeObject(forKey: Self.favoritesKey)
        defaults.removeObject(forKey: Self.sectionKey)
    }
}
