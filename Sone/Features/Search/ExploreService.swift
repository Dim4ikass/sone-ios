import Combine
import Foundation

/// The chart of one country, a playlist that Deezer renews every day.
struct ChartCountry: Identifiable, Equatable {
    /// ISO 3166 code, or "001" for the whole world.
    let code: String
    let playlist: DeezerPlaylist
    var id: String { code }

    static let world = "001"

    func name(in locale: Locale) -> String? { locale.localizedString(forRegionCode: code) }
}

struct DeezerGenre: Identifiable, Hashable {
    /// 0 stands for all genres.
    static let all: Int64 = 0

    let id: Int64
    let name: String
    let cover: String?
}

struct DeezerPlaylist: Identifiable, Hashable {
    let id: Int64
    let title: String
    let author: String?
    let cover: String?
    let trackCount: Int

    /// For `LibraryStore.importPlaylist(link:)`.
    var link: String { "https://www.deezer.com/playlist/\(id)" }
}

/// The large tiles of the search page.
enum ExploreTopic: String, CaseIterable, Identifiable {
    case charts, trends, genres, artists

    var id: String { rawValue }

    var titleKey: L10nKey {
        switch self {
        case .charts: return .charts
        case .trends: return .trends
        case .genres: return .genres
        case .artists: return .popularArtists
        }
    }
}

/// What is popular in one genre now.
struct GenreTrends {
    var songs: [Track] = []
    var artists: [DeezerArtist] = []
    var playlists: [DeezerPlaylist] = []
}

/// A playlist of the library with the number of songs that were started from it.
struct PlayedPlaylist: Identifiable, Equatable {
    let id: String
    let title: String
    let plays: Int
    let minutes: Int
    let trackCount: Int
}

/// What is popular elsewhere: charts by country, genres with their trends, playlists of Deezer. And
/// what is popular here: the playlists that are played most often.
@MainActor
final class ExploreService: ObservableObject {
    private enum StorageKey {
        static let country = "explore.country"
    }

    /// The world first, then by name.
    @Published private(set) var countries: [ChartCountry] = []
    @Published private(set) var country: ChartCountry?
    @Published private(set) var chart: [Track] = []
    @Published private(set) var genres: [DeezerGenre] = []
    /// Popular over all genres.
    @Published private(set) var trends = GenreTrends()
    @Published private(set) var mostPlayed: [PlayedPlaylist] = []
    @Published private(set) var isLoading = false
    @Published private(set) var problem: L10nKey?

    private let defaults: UserDefaults
    private let db = LibraryDatabase.shared
    private var loadedAt: Date?
    private var language = ""
    private var chartRun = 0
    private static let lifetime: TimeInterval = 3600

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Asks again after an hour, or when the language of the names changes.
    func load(locale: Locale, force: Bool = false) async {
        await loadMostPlayed()
        let language = locale.language.languageCode?.identifier ?? "en"
        let isFresh = loadedAt.map { Date().timeIntervalSince($0) < Self.lifetime } ?? false
        guard !isLoading, force || !isFresh || language != self.language else { return }
        isLoading = true
        defer { isLoading = false }
        problem = nil
        self.language = language
        do {
            async let countries = Deezer.chartCountries()
            async let genres = Deezer.genres(language: language)
            self.genres = try await genres
            self.countries = Self.sorted(try await countries, locale: locale)

            let wanted = [country?.code, defaults.string(forKey: StorageKey.country), Locale.current.region?.identifier,
                          ChartCountry.world]
            country = wanted.lazy.compactMap { code in self.countries.first { $0.code == code } }.first ?? self.countries.first
            async let chart: Void = loadChart()
            async let trends = trends(of: DeezerGenre.all)
            self.trends = try await trends
            try await chart
            loadedAt = Date()
        } catch {
            // The network reports a cancelled request as an error of its own.
            if !Task.isCancelled { problem = Self.message(for: error) }
        }
    }

    /// Forgets the chosen country. Everything is loaded again when the page is opened.
    func reset() {
        defaults.removeObject(forKey: StorageKey.country)
        chartRun += 1
        (country, loadedAt, problem) = (nil, nil, nil)
        (chart, mostPlayed, trends) = ([], [], GenreTrends())
    }

    func choose(_ country: ChartCountry) async {
        self.country = country
        defaults.set(country.code, forKey: StorageKey.country)
        chart = []
        await attempt { try await self.loadChart() }
    }

    /// The songs of an online playlist, without saving it.
    func tracks(of playlist: DeezerPlaylist) async throws -> [Track] {
        try await CatalogLoader.tracks(Deezer.songs(inPlaylist: playlist.id, limit: 100))
    }

    func trends(of genre: Int64) async throws -> GenreTrends {
        async let songs = Deezer.trendingSongs(genre: genre, limit: 50)
        async let artists = Deezer.trendingArtists(genre: genre, limit: 20)
        async let playlists = Deezer.trendingPlaylists(genre: genre, limit: 30)
        let hidden = try await db.hiddenMusic()
        return try await GenreTrends(
            songs: CatalogLoader.tracks(songs.filter { !hidden.covers(artist: $0.artist, title: $0.title) }),
            artists: artists.filter { !hidden.artists.contains(MixText.artistKey($0.name)) },
            playlists: playlists
        )
    }

    func loadMostPlayed() async {
        do { mostPlayed = try await db.mostPlayedPlaylists() } catch { problem = .libraryFailure }
    }

    // MARK: - Parts

    /// The answer for a country that is no longer chosen is dropped.
    private func loadChart() async throws {
        guard let country else { return }
        chartRun += 1
        let run = chartRun
        let tracks = try await tracks(of: country.playlist)
        if run == chartRun { chart = tracks }
    }

    private func attempt(_ work: () async throws -> Void) async {
        problem = nil
        do { try await work() } catch { if !Task.isCancelled { problem = Self.message(for: error) } }
    }

    static func message(for error: Error) -> L10nKey {
        switch error {
        case is URLError: return .errorOffline
        case is LibraryFailure: return .libraryFailure
        default: return .exploreFailed
        }
    }

    private static func sorted(_ countries: [ChartCountry], locale: Locale) -> [ChartCountry] {
        countries.map { ($0, $0.name(in: locale) ?? $0.code) }.sorted { left, right in
            if (left.0.code == ChartCountry.world) != (right.0.code == ChartCountry.world) {
                return left.0.code == ChartCountry.world
            }
            return left.1.compare(right.1, locale: locale) == .orderedAscending
        }.map(\.0)
    }
}

// MARK: - Deezer

extension Deezer {
    /// "Deezer Charts", the account that owns the charts of all countries.
    private static let chartAccount = 637_006_841

    /// Names in the titles "Top Germany". Everything else of the account is left out: yearly lists, lists of
    /// female artists and so on.
    private static let regions: [String: String] = [
        "Worldwide": ChartCountry.world, "Algeria": "DZ", "Argentina": "AR", "Australia": "AU", "Austria": "AT",
        "Belgium": "BE", "Bolivia": "BO", "Brazil": "BR", "Bulgaria": "BG", "Canada": "CA", "Chile": "CL",
        "Colombia": "CO", "Costa Rica": "CR", "Croatia": "HR", "Czech Republic": "CZ", "Denmark": "DK",
        "Ecuador": "EC", "Egypt": "EG", "El Salvador": "SV", "Estonia": "EE", "Finland": "FI", "France": "FR",
        "Germany": "DE", "Guatemala": "GT", "Honduras": "HN", "Hungary": "HU", "Indonesia": "ID", "Ireland": "IE",
        "Israel": "IL", "Italy": "IT", "Ivory Coast": "CI", "Jamaica": "JM", "Japan": "JP", "Jordan": "JO",
        "Kenya": "KE", "Latvia": "LV", "Lebanon": "LB", "Lithuania": "LT", "Malaysia": "MY", "Mexico": "MX",
        "Morocco": "MA", "Netherlands": "NL", "Nigeria": "NG", "Norway": "NO", "Paraguay": "PY", "Peru": "PE",
        "Philippines": "PH", "Poland": "PL", "Portugal": "PT", "Romania": "RO", "Russia": "RU", "Saudi Arabia": "SA",
        "Senegal": "SN", "Serbia": "RS", "Singapore": "SG", "Slovakia": "SK", "Slovenia": "SI", "South Africa": "ZA",
        "South Korea": "KR", "Spain": "ES", "Sweden": "SE", "Switzerland": "CH", "Thailand": "TH", "Tunisia": "TN",
        "Turkey": "TR", "UK": "GB", "USA": "US", "Ukraine": "UA", "United Arab Emirates": "AE", "Venezuela": "VE"
    ]

    static func chartCountries() async throws -> [ChartCountry] {
        var seen: Set<String> = []
        return try await rows("user/\(chartAccount)/playlists", limit: 200).compactMap(playlist).compactMap { list in
            guard list.title.hasPrefix("Top "), list.trackCount > 0, let code = regions[String(list.title.dropFirst(4))],
                  seen.insert(code).inserted else { return nil }
            return ChartCountry(code: code, playlist: list)
        }
    }

    /// - Parameter language: Deezer translates the names.
    static func genres(language: String) async throws -> [DeezerGenre] {
        try await get("genre", language: language)["data"].list.compactMap { row in
            guard let id = row["id"].int, let name = row["name"].string else { return nil }
            return DeezerGenre(id: id, name: name, cover: row["picture_medium"].string)
        }
    }

    static func trendingSongs(genre: Int64, limit: Int) async throws -> [DeezerSong] {
        try await rows("chart/\(genre)/tracks", limit: limit).compactMap { song($0, album: $0["album"]) }
    }

    static func trendingArtists(genre: Int64, limit: Int) async throws -> [DeezerArtist] {
        try await rows("chart/\(genre)/artists", limit: limit).compactMap(artist)
    }

    static func trendingPlaylists(genre: Int64, limit: Int) async throws -> [DeezerPlaylist] {
        try await rows("chart/\(genre)/playlists", limit: limit).compactMap(playlist)
    }

    static func songs(inPlaylist id: Int64, limit: Int) async throws -> [DeezerSong] {
        try await rows("playlist/\(id)/tracks", limit: limit).compactMap { song($0, album: $0["album"]) }
    }

    private static func playlist(_ row: JSON) -> DeezerPlaylist? {
        guard let id = row["id"].int, let title = row["title"].string else { return nil }
        return DeezerPlaylist(
            id: id, title: title, author: row["user"]["name"].string ?? row["creator"]["name"].string,
            cover: row["picture_medium"].string, trackCount: Int(row["nb_tracks"].int ?? 0)
        )
    }
}

// MARK: - Library

extension LibraryDatabase {
    func mostPlayedPlaylists(limit: Int = 10) throws -> [PlayedPlaylist] {
        try open().rows("""
        SELECT p.id,p.title,count(*) AS plays,CAST(round(total(h.listened_sec)/60) AS INTEGER) AS minutes,
          (SELECT count(*) FROM playlist_tracks x WHERE x.playlist_id=p.id) AS tracks
        FROM play_history h JOIN playlists p ON p.id=h.source_playlist_id
        GROUP BY p.id ORDER BY plays DESC,total(h.listened_sec) DESC,p.title COLLATE NOCASE LIMIT ?
        """, [String(limit)]).compactMap { row in
            guard let id = row["id"], let title = row["title"] else { return nil }
            func number(_ key: String) -> Int { Int(row[key] ?? "") ?? 0 }
            return PlayedPlaylist(
                id: id, title: title, plays: number("plays"), minutes: number("minutes"), trackCount: number("tracks")
            )
        }
    }
}
