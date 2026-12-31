import SwiftUI

/// Session-local palette entries only. Never retain images or publish cache writes.
@MainActor final class StudioTints: ObservableObject {
    enum Key: Hashable {
        case artwork(custom: String?, cover: String?)
        case station(String)
    }

    static let limit = 32
    private var values: [Key: CoverTones] = [:]
    private var order: [Key] = []

    func lookup(_ key: Key) -> CoverTones? { values[key] }

    func keep(_ tones: CoverTones, for key: Key) {
        if values.updateValue(tones, forKey: key) == nil {
            order.append(key)
            if order.count > Self.limit { values.removeValue(forKey: order.removeFirst()) }
        }
    }
}

/// A single local catalog for the three tabs. Rebuild only on demand after a library change.
@MainActor
final class StudioCatalog: ObservableObject {
    struct Snapshot {
        let revision: Int
        let artists: [LibraryArtist]
        let albums: [LibraryAlbum]
        let search: SearchIndex
    }

    @Published private(set) var snapshot: Snapshot?
    @Published private(set) var failed = false

    func load(_ revision: Int, likes: [String: LibraryAlbum]) async {
        guard snapshot?.revision != revision else { return }
        failed = false
        do {
            if snapshot != nil { try await Task.sleep(for: .milliseconds(120)) }
            let albums = try await LibraryDatabase.shared.albums()
            try Task.checkCancellation()
            let artists = try await LibraryDatabase.shared.artists()
            try Task.checkCancellation()
            let next = await Task.detached(priority: .userInitiated) {
                Snapshot(revision: revision, artists: artists, albums: LibraryAlbum.liked(likes, in: albums),
                         search: SearchIndex(artists: artists, albums: albums))
            }.value
            if !Task.isCancelled { snapshot = next }
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }
}

/// Keep old collections stable while a tab or detail screen covers them.
struct StudioCatalogLoader: View {
    @EnvironmentObject private var catalog: StudioCatalog
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var search: SearchStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.visualsPaused) private var paused
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let visible = !paused && phase == .active && router.isAtFirstScreen
        let needed = router.tab == .library || (router.tab == .search && !search.query.isEmpty)
            || (router.tab == .home && !library.data.likedAlbums.isEmpty)
        let revision = visible && needed ? library.revision : nil
        Color.clear
            .allowsHitTesting(false)
            .task(id: revision) {
                if let revision { await catalog.load(revision, likes: library.data.likedAlbums) }
            }
    }
}

struct StudioLibraryEntry: Identifiable {
    enum Target {
        case category(LibraryCategory), smart(SmartPlaylist), folder(PlaylistFolder)
        case playlist(LibraryPlaylist), artist(LibraryArtist), album(LibraryAlbum), track(Track)
    }

    let id: String
    let title: String
    let detail: String
    let target: Target
    let filter: LibraryCategory
    var pin: Pin? = nil

    struct Request: Equatable {
        let revision: Int
        let catalog: Int?
        let filter: LibraryCategory?
        let query: String
        let reversed: Bool
        let pins: [Pin]
        let subscriptions: [Subscription]
        let language: AppLanguage
    }

    struct Page {
        var entries: [StudioLibraryEntry] = []
        var queue: [Track] = []
        var letters: [LibraryLetter] = []
    }

    static func load(_ request: Request, data: LibrarySnapshot, catalog: StudioCatalog.Snapshot?) async -> Page {
        let task = Task.detached(priority: .userInitiated) {
            page(request, data: data, catalog: catalog, labels: request.language.strings)
        }
        return await withTaskCancellationHandler(operation: { await task.value }, onCancel: { task.cancel() })
    }

    /// Keep library pins in local order. Albums, artists and lists have no common last-played date.
    static func page(_ request: Request, data: LibrarySnapshot, catalog: StudioCatalog.Snapshot?,
                     labels: [L10nKey: String]) -> Page {
        let words = SongText.words(request.query)
        let stored = request.filter == .downloaded ? Set(data.downloads) : []
        var entries: [StudioLibraryEntry] = []
        func text(_ key: L10nKey) -> String { labels[key] ?? "" }
        func count(_ value: Int) -> String { String(format: text(.trackCount), value) }
        func add(_ entry: StudioLibraryEntry) {
            guard words.isEmpty || words.allSatisfy(SongText.fold(entry.title + " " + entry.detail).contains) else { return }
            entries.append(entry)
        }
        if request.filter == nil {
            for category in [LibraryCategory.favorites, .songs, .downloaded, .radio, .playlists] {
                let detail: String
                switch category {
                case .favorites: detail = count(data.favorites.count)
                case .songs: detail = count(data.tracks.count)
                case .downloaded: detail = text(.downloadedHint)
                case .radio: detail = text(.studioLive)
                default: detail = text(.library)
                }
                add(Self(id: "category\n" + category.id, title: text(category.titleKey), detail: detail,
                         target: .category(category), filter: category))
            }
        }
        if request.filter == .playlists || request.filter == nil {
            for item in SmartPlaylist.allCases {
                add(Self(id: "smart\n" + item.rawValue, title: text(item.titleKey), detail: text(.smartPlaylists),
                         target: .smart(item), filter: .playlists))
            }
            for folder in data.folders {
                add(Self(id: "folder\n" + folder.id, title: folder.title, detail: text(.studioFolder),
                         target: .folder(folder), filter: .playlists))
            }
            for list in data.playlists {
                let pin = Pin(list)
                let detail = text(.resumeRowPlaylist) + " · " + count(list.entries.count)
                add(Self(id: pin.id, title: list.title, detail: detail, target: .playlist(list), filter: .playlists, pin: pin))
            }
        }
        if request.filter == .artists || request.filter == nil {
            for artist in LibraryArtist.followed(request.subscriptions, in: catalog?.artists ?? []) {
                if Task.isCancelled { return Page() }
                let pin = Pin(artist)
                add(Self(id: pin.id, title: artist.name, detail: text(.studioArtist), target: .artist(artist),
                         filter: .artists, pin: pin))
            }
        }
        if request.filter == .albums || request.filter == nil {
            for album in catalog?.albums ?? [] where data.likedAlbums[album.id] != nil {
                if Task.isCancelled { return Page() }
                let pin = Pin(album)
                let detail = [text(.resumeRowAlbum), album.artist].filter { !$0.isEmpty }.joined(separator: " · ")
                add(Self(id: pin.id, title: album.title, detail: detail, target: .album(album), filter: .albums, pin: pin))
            }
        }
        if request.filter == .downloaded || (request.filter == nil && !words.isEmpty) {
            for track in data.tracks {
                if Task.isCancelled { return Page() }
                guard request.filter == nil || track.site == nil || stored.contains(track.id) else { continue }
                add(Self(id: "track\n" + track.id, title: track.title, detail: track.artist ?? text(.unknownArtist),
                         target: .track(track), filter: .songs))
            }
        }
        guard !Task.isCancelled else { return Page() }
        let ranks = Dictionary(request.pins.enumerated().map { ($1.id, $0) }, uniquingKeysWith: min)
        // A superseded search should not finish a full locale-aware sort in the background.
        var comparisons = 0
        do {
            try entries.sort { lhs, rhs in
                comparisons += 1
                if comparisons.isMultiple(of: 256) { try Task.checkCancellation() }
                let l = ranks[lhs.id] ?? Int.max, r = ranks[rhs.id] ?? Int.max
                if l != r { return l < r }
                let order = lhs.title.localizedStandardCompare(rhs.title)
                if order == .orderedSame { return lhs.id < rhs.id }
                return order == (request.reversed ? .orderedDescending : .orderedAscending)
            }
        } catch {
            return Page()
        }
        let letters = LibraryLetter.sections(entries, key: { $0.id }, name: { ranks[$0.id] == nil ? $0.title : nil })
        return Page(entries: entries, queue: entries.compactMap {
            if case .track(let track) = $0.target { return track }
            return nil
        }, letters: letters)
    }
}
