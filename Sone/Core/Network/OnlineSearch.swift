import Foundation

/// One search over the library, YouTube, SoundCloud and the Deezer catalog.
enum OnlineSearch {
    static let sites: [OnlineSite] = [.youtube, .soundcloud, .deezer]

    struct Results {
        /// Every recording once, best first, without those that the library shows anyway.
        var all: [Track] = []
        /// Sites without an answer. The others still count.
        var failed: [OnlineSite] = []
        /// Preserve native ordering even if another provider won the combined ranking.
        var bySite: [OnlineSite: [Track]] = [:]

        func tracks(on site: OnlineSite?) -> [Track] {
            guard let site else { return all }
            return bySite[site] ?? all.filter { $0.site == site }
        }

        func failures(on site: OnlineSite?) -> [OnlineSite] {
            guard let site else { return failed }
            return failed.filter { $0 == site }
        }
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
        _ query: String, library: [LibraryDatabase.LibraryHit], preview: @escaping @MainActor (Results) -> Void
    ) async throws -> Results {
        let words = SongText.words(query)
        guard !words.isEmpty, query.utf8.count <= 1024 else { return Results() }
        let known = library.map(\.print)
        let matching = library.filter { $0.rank < 4 }.count
        var lists = Array(repeating: [OnlineTrack](), count: sites.count)
        var failed = Set<OnlineSite>()
        // Keep native source lists available even when a recording is already in the library.
        var stored: [Track] = []
        var seen = Set<String>()
        var result = Results()
        try await withThrowingTaskGroup(of: (Int, [OnlineTrack]?).self) { group in
            for (index, site) in sites.enumerated() {
                group.addTask { (index, try? await tracks(query, on: site)) }
            }
            var remaining = sites.count
            for try await (index, answer) in group {
                try Task.checkCancellation()
                remaining -= 1
                guard let answer else { failed.insert(sites[index]); continue }
                let unique = answer.filter { seen.insert(key($0)).inserted }
                guard !unique.isEmpty else { continue }
                let added = try await LibraryDatabase.shared.store(unique)
                try Task.checkCancellation()
                stored.append(contentsOf: added)
                lists[index] = unique
                let merged = SongRanking.rank(lists, query: words, known: known, matching: matching)
                result = project(merged: merged, lists: lists, stored: stored, failed: [])
                if remaining > 0 { await preview(result) }
            }
        }
        try Task.checkCancellation()
        result.failed = sites.filter(failed.contains)
        return result
    }

    private static func key(_ song: OnlineTrack) -> String { "\(song.site.rawValue):\(song.id)" }

    static func project(merged: [OnlineTrack], lists: [[OnlineTrack]], stored: [Track], failed: [OnlineSite]) -> Results {
        var lookup: [String: Track] = [:]
        for track in stored {
            if let id = track.storedKey { lookup[id] = track }
        }
        var seen = Set<String>()
        func selected(_ rows: [OnlineTrack]) -> [Track] {
            seen.removeAll(keepingCapacity: true)
            return rows.compactMap { song in
                let id = key(song)
                return seen.insert(id).inserted ? lookup[id] : nil
            }
        }
        let tracks = selected(lists.flatMap { $0 })
        let groups = Dictionary(grouping: tracks, by: { $0.site })
        var result = Results(all: selected(merged), failed: failed)
        for site in sites { result.bySite[site] = groups[site] ?? [] }
        return result
    }
}
