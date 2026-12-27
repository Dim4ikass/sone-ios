import Combine
import Foundation

@MainActor
final class HomeResumeStore: ObservableObject {
    static let shared = HomeResumeStore()

    /// Playlists and albums that were played, the last one first.
    @Published private(set) var items: [HomeResumeItem] = []

    private let defaults: UserDefaults
    private let database: LibraryDatabase
    private var run = 0

    init(defaults: UserDefaults = .standard, database: LibraryDatabase = .shared) {
        self.defaults = defaults
        self.database = database
    }

    func remember(_ album: LibraryAlbum, at date: Date = Date()) async {
        HomeResumeLog.record(album.id, at: date, in: defaults)
        await load()
    }

    /// The last call wins. The old list stays if the library cannot be read.
    func load() async {
        run += 1
        let current = run
        guard let playlists = try? await database.recentlyPlayedPlaylists(limit: HomeResume.limit) else { return }
        let log = HomeResumeLog.load(defaults)
        var albums: [LibraryAlbum] = []
        if !log.isEmpty {
            guard let found = try? await database.albums() else { return }
            albums = found
        }
        guard current == run else { return }
        let merged = HomeResume.merge(playlists: playlists, log: log, albums: albums)
        if merged != items { items = merged }
    }

    func clear() {
        run += 1
        HomeResumeLog.clear(defaults)
        items = []
    }
}
