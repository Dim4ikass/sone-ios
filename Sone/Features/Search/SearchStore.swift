import Combine
import Foundation

@MainActor
final class SearchStore: ObservableObject {
    @Published var query = ""
    @Published private(set) var library: [Track] = []
    @Published private(set) var online = OnlineSearch.Results()
    @Published private(set) var isSearching = false

    /// The query is a link to a playlist or an album, or a short link that may lead to one.
    var hasPlaylistLink: Bool { PlaylistLink.isLink(query) && PlaylistLink(query)?.isSong != true }

    /// The query that the results belong to.
    private var finished = ""

    /// The library answers at once. The sites are asked when nothing was typed for a moment.
    /// Cancelled by the next letter.
    func search() async {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query != finished else { return }
        finished = ""
        online = OnlineSearch.Results()
        if PlaylistLink.isLink(query) {
            library = []
            await open(query)
            return
        }
        let words = SongText.words(query)
        guard !words.isEmpty else {
            library = []
            isSearching = false
            return
        }
        isSearching = true
        let hits = (try? await LibraryDatabase.shared.search(words)) ?? []
        guard !Task.isCancelled else { return }
        library = hits.map(\.track)

        do {
            try await Task.sleep(for: .milliseconds(450))
            let found = try await OnlineSearch.search(query, library: hits)
            try Task.checkCancellation()
            online = found
            // After a failure the same words may be tried again.
            finished = found.failed.isEmpty ? query : ""
        } catch {
            // The next search has taken over.
            if Task.isCancelled { return }
            online.failed = OnlineSearch.sites
        }
        isSearching = false
    }

    /// A link to one song shows this song. For a playlist, the screen offers the import.
    private func open(_ query: String) async {
        guard let link = PlaylistLink(query), link.isSong else {
            isSearching = false
            return
        }
        isSearching = true
        do {
            try await Task.sleep(for: .milliseconds(300))
            // Only VK answers with names, and it has no links to a single song.
            guard case .playlist(let found) = try await PlaylistImporter.load(query) else { throw PlaylistImportFailure.link }
            let tracks = try await LibraryDatabase.shared.store(found.tracks)
            try Task.checkCancellation()
            online.all = tracks
            finished = query
        } catch {
            if Task.isCancelled { return }
            // An empty answer reads as "nothing found".
            if !(error is PlaylistImportFailure) { online.failed = [link.site].compactMap { $0 } }
        }
        isSearching = false
    }

    func reset() {
        query = ""
        library = []
        online = OnlineSearch.Results()
        finished = ""
        isSearching = false
    }
}
