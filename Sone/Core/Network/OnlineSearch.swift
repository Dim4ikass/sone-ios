import Foundation

/// One search over the library, YouTube, SoundCloud and the Deezer catalog.
enum OnlineSearch {
    static let sites: [OnlineSite] = [.youtube, .soundcloud, .deezer]

    struct Results {
        /// Every recording once, best first, without those that the library shows anyway.
        var all: [Track] = []
        /// Sites without an answer. The others still count.
        var failed: [OnlineSite] = []
    }

    static func tracks(_ query: String, on site: OnlineSite) async throws -> [OnlineTrack] {
        switch site {
        case .youtube: return try await YouTube.shared.search(query)
        case .soundcloud: return try await SoundCloud.shared.search(query)
        case .deezer:
            let rows = try await Deezer.rows("search/track", [("q", query)], limit: 20)
            return rows.compactMap { Deezer.song($0, album: $0["album"])?.track }
        case .spotify: return []
        }
    }

    /// Asks all sites at the same time. What they find is stored as a preview.
    static func search(
        _ query: String, library: [LibraryDatabase.LibraryHit], preview: @escaping @MainActor ([Track]) -> Void
    ) async throws -> Results {
        let words = SongText.words(query)
        guard !words.isEmpty, query.utf8.count <= 1024 else { return Results() }
        let known = library.map(\.print)
        let matching = library.filter { $0.rank < 4 }.count
        var lists = Array(repeating: [OnlineTrack](), count: sites.count)
        var failed = Set<OnlineSite>()
        // Show the first useful answer while slower sites finish. Final ranking always uses source order.
        try await withThrowingTaskGroup(of: (Int, [OnlineTrack]?).self) { group in
            for (index, site) in sites.enumerated() {
                group.addTask { (index, try? await tracks(query, on: site)) }
            }
            var shown = false
            var remaining = sites.count
            for try await (index, answer) in group {
                try Task.checkCancellation()
                remaining -= 1
                guard let answer else { failed.insert(sites[index]); continue }
                lists[index] = answer
                if !shown && remaining > 0 && !answer.isEmpty {
                    let first = SongRanking.rank([answer], query: words, known: known, matching: matching)
                    if !first.isEmpty {
                        let rows = try await LibraryDatabase.shared.store(first)
                        try Task.checkCancellation()
                        await preview(rows)
                        shown = true
                    }
                }
            }
        }
        try Task.checkCancellation()
        let merged = SongRanking.rank(lists, query: words, known: known, matching: matching)
        return Results(all: try await LibraryDatabase.shared.store(merged), failed: sites.filter(failed.contains))
    }
}
