import Foundation

/// One search over the library, YouTube and SoundCloud.
enum OnlineSearch {
    static let sites: [OnlineSite] = [.youtube, .soundcloud]

    struct Results {
        /// Every recording once, best first, without those that the library shows anyway.
        var all: [Track] = []
        /// The complete answer of each site.
        var bySite: [OnlineSite: [Track]] = [:]
        /// Sites without an answer. The others still count.
        var failed: [OnlineSite] = []
    }

    static func tracks(_ query: String, on site: OnlineSite) async throws -> [OnlineTrack] {
        switch site {
        case .youtube: return try await YouTube.shared.search(query)
        case .soundcloud: return try await SoundCloud.shared.search(query)
        case .deezer, .spotify: return []
        }
    }

    /// Asks all sites at the same time. What they find is stored as a preview.
    static func search(_ query: String, library: [LibraryDatabase.LibraryHit]) async throws -> Results {
        let words = SongText.words(query)
        guard !words.isEmpty, query.utf8.count <= 1024 else { return Results() }
        let answers = try await sites.concurrentMap { site in
            (site, try? await tracks(query, on: site))
        }
        try Task.checkCancellation()

        let database = LibraryDatabase.shared
        var results = Results()
        results.failed = answers.filter { $0.1 == nil }.map(\.0)
        for (site, found) in answers {
            guard let found else { continue }
            let ranked = SongRanking.rank([found], query: words, known: [], matching: 0)
            results.bySite[site] = try await database.store(ranked)
        }
        let merged = SongRanking.rank(
            answers.map { $0.1 ?? [] },
            query: words,
            known: library.map(\.print),
            matching: library.filter { $0.rank < 4 }.count
        )
        results.all = try await database.store(merged)
        return results
    }
}
