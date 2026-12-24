import Combine
import Foundation

enum SearchScope: Hashable, CaseIterable {
    case all, library, youtube, soundcloud

    var site: OnlineSite? {
        switch self {
        case .all, .library: return nil
        case .youtube: return .youtube
        case .soundcloud: return .soundcloud
        }
    }
}

@MainActor
final class SearchStore: ObservableObject {
    @Published var query = ""
    @Published var scope = SearchScope.all
    @Published private(set) var library: [Track] = []
    @Published private(set) var online = OnlineSearch.Results()
    @Published private(set) var isSearching = false

    /// The query that the results belong to.
    private var finished = ""

    /// The library answers at once. The sites are asked when nothing was typed for a moment.
    /// Cancelled by the next letter.
    func search() async {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query != finished else { return }
        finished = ""
        online = OnlineSearch.Results()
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
}
