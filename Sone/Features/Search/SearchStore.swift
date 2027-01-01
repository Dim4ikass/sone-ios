import Combine
import Foundation

@MainActor
final class SearchStore: ObservableObject {
    @Published var query = "" {
        didSet {
            guard query != oldValue else { return }
            queryRevision += 1
            let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty || PlaylistLink.isLink(text) {
                if filter != .all { filter = .all }
            } else if text == oldValue.trimmingCharacters(in: .whitespacesAndNewlines) {
                return
            }
            // Both result views read the new text before SwiftUI starts its next search task.
            discardResults()
        }
    }
    @Published private(set) var library: [Track] = []
    @Published private(set) var approximate = false
    @Published private(set) var online = OnlineSearch.Results()
    @Published private(set) var isSearching = false
    @Published var filter = SearchFilter.all
    @Published private(set) var history: SearchHistory
    @Published private(set) var historyArt: [String: Track] = [:]
    @Published private(set) var index = SearchIndex()

    /// The query is a link to a playlist or an album, or a short link that may lead to one.
    var hasPlaylistLink: Bool { PlaylistLink.isLink(query) && PlaylistLink(query)?.isSong != true }

    /// The query that the results belong to.
    private var finished: String?
    private let defaults: UserDefaults
    private var scope: String
    private(set) var session = UUID()
    private var queryRevision = 0
    private var pending: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let key = SearchHistory.scope(SyncAccount.load(from: defaults))
        scope = key
        history = SearchHistory(from: defaults, scope: key)
    }

    func select(_ account: SyncAccount?) {
        let target = SearchHistory.scope(account)
        guard target != scope else { return }
        clearResults()
        scope = target
        history = SearchHistory(from: defaults, scope: target)
    }

    /// Cancel expensive local scans and network calls on a new letter or account.
    func search() async {
        guard !Task.isCancelled else { return }
        pending?.cancel()
        let request = Task { await run() }
        pending = request
        await withTaskCancellationHandler(operation: { await request.value }, onCancel: { request.cancel() })
        if pending == request {
            pending = nil
            if isSearching { isSearching = false }
        }
    }

    private func run() async {
        guard !Task.isCancelled else { return }
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query != finished else { return }
        clearMatches()
        if PlaylistLink.isLink(query) {
            await open(query)
            return
        }
        let words = SongText.words(query)
        guard !words.isEmpty else { return }
        isSearching = true
        guard (try? await Task.sleep(for: .milliseconds(150))) != nil else { return }
        let hits = (try? await LibraryDatabase.shared.search(words, suggest: true)) ?? []
        guard !Task.isCancelled else { return }
        approximate = hits.first?.rank == 5
        library = hits.map(\.track)
        guard filter != .library else { return }

        do {
            try await Task.sleep(for: .milliseconds(300))
            let found = try await OnlineSearch.search(query, library: hits) { partial in
                if !Task.isCancelled { self.online = partial }
            }
            try Task.checkCancellation()
            online = found
            // After a failure the same words may be tried again.
            finished = found.failed.isEmpty ? query : nil
        } catch {
            // The next search has taken over.
            if Task.isCancelled { return }
            online.failed = OnlineSearch.sites
        }
    }

    /// A link to one song shows this song. For a playlist, the screen offers the import.
    private func open(_ query: String) async {
        guard let link = PlaylistLink(query), link.isSong else { return }
        isSearching = true
        do {
            try await Task.sleep(for: .milliseconds(300))
            // Only VK answers with names, and it has no links to a single song.
            guard case .playlist(let found) = try await PlaylistImporter.load(query) else { throw PlaylistImportFailure.link }
            try Task.checkCancellation()
            let tracks = try await LibraryDatabase.shared.store(found.tracks)
            try Task.checkCancellation()
            online.all = tracks
            finished = query
        } catch {
            if Task.isCancelled { return }
            // An empty answer reads as "nothing found".
            if !(error is PlaylistImportFailure) { online.failed = [link.site].compactMap { $0 } }
        }
    }

    /// Artists and albums of the library, for the filters.
    func loadIndex() async {
        let current = session
        let database = LibraryDatabase.shared
        guard let artists = try? await database.artists(), let albums = try? await database.albums() else { return }
        let index = await Task.detached(priority: .userInitiated) { SearchIndex(artists: artists, albums: albums) }.value
        if !Task.isCancelled && session == current { self.index = index }
    }

    // MARK: - History

    func loadHistoryArt() async {
        let current = session
        let ids = Set(history.art.values)
        guard !ids.isEmpty else { historyArt = [:]; return }
        let tracks = (try? await LibraryDatabase.shared.tracks(Array(ids))) ?? []
        guard !Task.isCancelled, current == session, ids == Set(history.art.values) else { return }
        historyArt = Dictionary(uniqueKeysWithValues: tracks.map { ($0.id, $0) })
    }

    /// Keeps the query. Not with every letter, only when it was sent or has led to something. Links are no words to look for.
    func remember(_ track: Track? = nil, in origin: UUID? = nil) {
        if let origin, origin != session { return }
        guard !SongText.words(query).isEmpty, !PlaylistLink.isLink(query) else { return }
        change { $0.add(query, track: track?.id) }
        if let track, history.art.values.contains(track.id) { historyArt[track.id] = track }
    }

    func captureSelection() -> (Track) -> Void {
        let current = session, revision = queryRevision
        return { [weak self] track in
            guard let self, self.queryRevision == revision else { return }
            self.remember(track, in: current)
        }
    }

    func repeatQuery(_ query: String) {
        self.query = query
        change { $0.add(query) }
    }

    func forget(_ query: String) {
        change { $0.remove(query) }
    }

    func clearHistory() {
        change { $0.clear() }
    }

    private func change(_ edit: (inout SearchHistory) -> Void) {
        var changed = history
        edit(&changed)
        guard changed != history else { return }
        history = changed
        historyArt = historyArt.filter { changed.art.values.contains($0.key) }
        changed.save(in: defaults, scope: scope)
    }

    /// Back to the state after installing.
    func reset() {
        SearchHistory.reset(in: defaults)
        history = SearchHistory()
        clearResults()
    }

    private func clearResults() {
        session = UUID()
        historyArt = [:]
        filter = .all
        index = SearchIndex()
        if query.isEmpty { discardResults() } else { query = "" }
    }

    private func discardResults() {
        pending?.cancel()
        pending = nil
        if isSearching { isSearching = false }
        clearMatches()
    }

    private func clearMatches() {
        finished = nil
        if approximate { approximate = false }
        if !library.isEmpty { library = [] }
        if !online.all.isEmpty || !online.failed.isEmpty || !online.bySite.isEmpty { online = OnlineSearch.Results() }
    }
}
