import Combine
import Foundation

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
    @Published private(set) var chartDays = 0
    @Published var period = ChartArchive.Period.current {
        didSet { if oldValue != period { Task { await selectPeriod() } } }
    }
    private var selectionRun = 0
    private var currentChart: [Track] = []
    @Published private(set) var genres: [DeezerGenre] = []
    /// Popular over all genres.
    @Published private(set) var trends = GenreTrends()
    @Published private(set) var mostPlayed: [PlayedPlaylist] = []
    @Published private(set) var isLoading = false
    @Published private(set) var problem: L10nKey?

    private let defaults: UserDefaults
    private let db = LibraryDatabase.shared
    private var generation = 0
    private var loadedAt: Date?
    private var language = ""
    private var chartRun = 0
    private static let lifetime: TimeInterval = 3600

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Asks again after an hour, or when the language of the names changes.
    func load(locale: Locale, force: Bool = false) async {
        let current = generation
        await loadMostPlayed()
        guard current == generation, !Task.isCancelled else { return }
        let language = locale.language.languageCode?.identifier ?? "en"
        let isFresh = loadedAt.map { Date().timeIntervalSince($0) < Self.lifetime } ?? false
        guard !isLoading, force || !isFresh || language != self.language else { return }
        isLoading = true
        defer { if current == generation { isLoading = false } }
        problem = nil
        // A cancelled language switch must never reuse the previous language's freshness.
        loadedAt = nil
        do {
            async let countries = Deezer.chartCountries()
            async let genres = Deezer.genres(language: language)
            let loadedGenres = try await genres
            guard current == generation, !Task.isCancelled else { return }
            self.genres = loadedGenres
            let loadedCountries = try await countries
            guard current == generation, !Task.isCancelled else { return }
            self.countries = Self.sorted(loadedCountries, locale: locale)

            let wanted = [country?.code, defaults.string(forKey: StorageKey.country), Locale.current.region?.identifier,
                          ChartCountry.world]
            country = wanted.lazy.compactMap { code in self.countries.first { $0.code == code } }.first ?? self.countries.first
            let run = beginChart()
            async let chart: Void = loadChart(run)
            async let trends = trends(of: DeezerGenre.all)
            let loadedTrends = try await trends
            guard current == generation, !Task.isCancelled else { return }
            self.trends = loadedTrends
            do { try await chart } catch { if run == chartRun { throw error } }
            guard current == generation, !Task.isCancelled else { return }
            self.language = language
            loadedAt = Date()
        } catch {
            // The network reports a cancelled request as an error of its own.
            if current == generation && !Task.isCancelled { problem = Self.message(for: error) }
        }
    }

    /// Forgets the chosen country. Everything is loaded again when the page is opened.
    func reset() {
        defaults.removeObject(forKey: StorageKey.country)
        generation += 1
        isLoading = false
        countries = []
        genres = []
        chartRun += 1
        selectionRun += 1
        chartDays = 0
        currentChart = []
        period = .current
        (country, loadedAt, problem) = (nil, nil, nil)
        (chart, mostPlayed, trends) = ([], [], GenreTrends())
    }

    func choose(_ country: ChartCountry) async {
        self.country = country
        defaults.set(country.code, forKey: StorageKey.country)
        chart = []
        currentChart = []
        chartDays = 0
        selectionRun += 1
        problem = nil
        let run = beginChart()
        do { try await loadChart(run) }
        catch { if run == chartRun && !Task.isCancelled { problem = Self.message(for: error) } }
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
        let current = generation
        do {
            let lists = try await db.mostPlayedPlaylists()
            if current == generation && !Task.isCancelled { mostPlayed = lists }
        } catch {
            if current == generation && !Task.isCancelled { problem = .libraryFailure }
        }
    }

    // MARK: - Parts

    /// Reserve the country selection before the child task can be delayed by another selection.
    private func beginChart() -> Int {
        chartRun += 1
        return chartRun
    }

    private func loadChart(_ run: Int) async throws {
        guard run == chartRun, !Task.isCancelled, let country else { return }
        let songs = try await Deezer.songs(inPlaylist: country.playlist.id, limit: 100)
        guard run == chartRun, !Task.isCancelled, !songs.isEmpty else { return }
        let tracks = try await CatalogLoader.tracks(songs)
        guard run == chartRun, !Task.isCancelled else { return }
        _ = await ChartHistory.shared.ranking(country: country, period: .current, update: songs)
        guard run == chartRun, !Task.isCancelled else { return }
        currentChart = tracks
        await selectPeriod()
    }

    private func selectPeriod() async {
        selectionRun += 1
        let run = selectionRun
        guard let country else { return }
        if period == .current {
            chart = currentChart
            chartDays = currentChart.isEmpty ? 0 : 1
            return
        }
        chart = []
        chartDays = 0
        let result = await ChartHistory.shared.ranking(country: country, period: period)
        guard run == selectionRun, !Task.isCancelled else { return }
        do {
            let tracks = try await CatalogLoader.tracks(result.songs)
            guard run == selectionRun, !Task.isCancelled else { return }
            chartDays = result.count
            chart = tracks
        } catch {
            if run == selectionRun && !Task.isCancelled { problem = Self.message(for: error) }
        }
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
