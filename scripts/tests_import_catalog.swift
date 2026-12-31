import Foundation

private actor CatalogCalls {
    private(set) var count = 0
    func next() -> Int { count += 1; return count }
}

func testImportCatalog(_ root: URL) async throws {
    try await testArtistPage(root.appendingPathComponent("artist-page"))
    try await testCatalogCooldown()
    try await testIncompleteSearches(root.appendingPathComponent("partial"))
    try await testCatalogRecovery(root.appendingPathComponent("recovered"))

    let duet = SongLine(artist: "One, Two", title: "Star", duration: 200)
    let joined = queueSong("Star", by: "One & Two")
    check(SongMatcher.best([joined], for: duet) == joined, "import: ordered collaboration with an ampersand")
    let reversed = SongLine(artist: "One & Two", title: "Star", duration: 200)
    check(SongMatcher.best([queueSong("Star", by: duet.artist)], for: reversed) != nil,
          "import: ordered collaboration with a comma")
    check(SongMatcher.best([queueSong("Star", by: "Two & One"), queueSong("Star", by: "One, Three"),
                            queueSong("Star (Live)", by: "One & Two")], for: duet) == nil,
          "import: different order, partner and version are not aliases")
    check(SongMatcher.best([queueSong("★")], for: queueLine("☆")) == nil,
          "import: distinct symbol-only titles by the same artist cannot match")
}

private func testCatalogCooldown() async throws {
    for status in [401, 403] {
        let calls = CatalogCalls()
        let denied = SongMatcher.Catalog { _ in
            _ = await calls.next()
            throw OnlineFailure.refused(status)
        }
        let available = SongMatcher.Catalog { queueSong($0.title) }
        let providers: [SongMatcher.Source] = [
            { try await denied.search($0) }, { try await available.search($0) }
        ]
        var matches = 0
        for index in 0..<20 {
            let line = queueLine(String(index))
            let result = try await SongMatcher.match(line, using: providers)
            if result.title == line.title { matches += 1 }
        }
        let count = await calls.count
        check(count == 1 && matches == 20, "import: a refused endpoint cools down independently (\(status))")
        do {
            let limited: SongMatcher.Source = { _ in throw OnlineFailure.rateLimited }
            _ = try await SongMatcher.match(queueLine("Wait"), using: [providers[0], limited])
            check(false, "import: an endpoint cooldown cannot swallow another provider's 429")
        } catch OnlineFailure.rateLimited {}
    }
}

private func testArtistPage(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder)
    let names = ["First", "Second", "Third", "Fourth", "Fifth", "First (Live)"]
    let input = MusicTransfer(name: "Profile", lists: [
        .init(title: "Songs", key: "p", names: names.map(queueLine))
    ])
    let pages = CatalogCalls()
    let singles = CatalogCalls()
    let job = try await db.enqueueImport(input, id: UUID(), kind: .profile)
    let result = try await BulkImport.process(job, in: db, find: { line in
        _ = await singles.next()
        return queueSong(line.title)
    }, artistPage: { _ in
        _ = await pages.next()
        return names.dropLast().map { queueSong($0) } + [queueSong("First (Live)", by: "Someone Else")]
    })
    let pageCount = await pages.count
    let singleCount = await singles.count
    check(pageCount == 1 && singleCount == 1 && result.progress.found == 6,
          "import: one artist page supplies five titles and a mismatched edition still needs a direct match")
    let snapshot = try await db.snapshot()
    let saved = snapshot.playlists.first?.entries.compactMap { snapshot.items[$0.trackID]?.title }
    check(saved == names, "import: grouped and single results keep the original playlist order")
}

private func testIncompleteSearches(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder)
    let input = MusicTransfer(name: "Profile", lists: [
        .init(title: "Songs", key: "p", names: ["Partial", "Absent", "Present"].map(queueLine))
    ])
    let job = try await db.enqueueImport(input, id: UUID(), kind: .profile)
    let blocked = SongMatcher.Catalog { _ in throw OnlineFailure.refused(403) }
    let result = try await BulkImport.process(job, in: db, find: { line in
        if line.title == "Absent" { throw OnlineFailure.noMatch }
        if line.title == "Present" { return queueSong(line.title) }
        return try await SongMatcher.match(line, using: [{ try await blocked.search($0) }, { _ in nil }])
    })
    check(result.progress.phase == .completed && result.progress.found == 1 && result.progress.incomplete == 1
          && result.progress.missing == 1 && result.progress.retryCount == 2,
          "import: partial search does not suspend later songs or count as a definitive miss")
    let partial = queueLine("Partial")
    let absent = queueLine("Absent")
    let hits = try await db.importLookup([partial.importKey: partial, absent.importKey: absent])
    check(hits[partial.importKey] == nil && hits[absent.importKey] != nil,
          "import: only the confirmed miss enters the negative cache")
    let reopened = LibraryDatabase(folder: folder)
    let retry = try await reopened.retryImport(id: UUID(), incompleteOnly: true)
    let packet = try await reopened.importPacket(retry)
    check(retry.progress.total == 1 && packet.entries.map { $0.line?.title } == ["Partial"],
          "import: targeted retry survives a restart and isolates a mixed sparse packet")
    let afterRetry = try await BulkImport.process(retry, in: reopened, find: { queueSong($0.title) })
    check(afterRetry.progress.found == 1 && afterRetry.progress.incomplete == 0 && afterRetry.progress.retryCount == 1,
          "import: targeted retry preserves the other hole")
    let all = try await reopened.retryImport(id: UUID())
    _ = try await BulkImport.process(all, in: reopened, find: { queueSong($0.title) })
    let snapshot = try await reopened.snapshot()
    let titles = snapshot.playlists.first?.entries.compactMap { snapshot.items[$0.trackID]?.title }
    check(titles == ["Partial", "Absent", "Present"], "import: selective and regular retries preserve source order")
}

private func testCatalogRecovery(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder)
    let titles = (0..<30).map(String.init)
    let input = MusicTransfer(name: "Profile", lists: [.init(title: "Songs", key: "p", names: titles.map(queueLine))])
    let job = try await db.enqueueImport(input, id: UUID(), kind: .profile)
    let attempts = CatalogCalls()
    let recovered = SongMatcher.Catalog(cooldown: 0) { line in
        if line.title == "0", await attempts.next() == 1 { throw OnlineFailure.refused(401) }
        return queueSong(line.title)
    }
    let result = try await BulkImport.process(job, in: db, find: { line in
        try await SongMatcher.match(line, using: [{ try await recovered.search($0) }, { _ in nil }])
    })
    let count = await attempts.count
    check(count == 2 && result.progress.found == titles.count && result.progress.retryCount == 0,
          "import: one automatic recheck recovers a refused endpoint without delaying later songs")
}
