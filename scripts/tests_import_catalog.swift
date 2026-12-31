import Foundation

private actor CatalogCalls {
    private(set) var count = 0
    func next() -> Int { count += 1; return count }
}

func testImportCatalog(_ root: URL) async throws {
    try await testImportPages(root.appendingPathComponent("shared-pages"))
    try await testSelectiveProviders(root.appendingPathComponent("only-pending"))
    try await testArtistPage(root.appendingPathComponent("artist-page"))
    try await testRetryEditions(root.appendingPathComponent("editions"))
    try await testCatalogCooldown()
    try await testSharedCooldown()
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
    let symbol = SongLine(artist: "Sample", title: "★")
    check(SongMatcher.best([queueSong("☆"), queueSong("★")], for: symbol) == queueSong("★"),
          "import: exact symbol-only title without a duration")
    for (wanted, other) in [("Live in Rome", "Live in Oslo"), ("2019 Remaster", "2024 Remaster"),
                            ("feat. Sam", "feat. Kim"), ("Club Mix", "Extended Club Mix")] {
        check(SongMatcher.best([queueSong("Star (\(other))")], for: queueLine("Star (\(wanted))")) == nil,
              "import: preserve the entire edition and all named guests")
    }
}

private func testSharedCooldown() async throws {
    let pages = SongMatcher.Pages()
    let calls = CatalogCalls()
    let catalog = SongMatcher.Catalog(.deezer) { _ in
        let count = await calls.next()
        if count == 1 {
            try await Task.sleep(for: .milliseconds(50))
            throw OnlineFailure.refused(503)
        }
        if count == 2 { return [queueSong("Available")] }
        throw OnlineFailure.refused(403)
    }
    let line = queueLine("Available")
    async let a = try? catalog.search(line, pages: pages)
    async let b = try? catalog.search(line, pages: pages)
    let attempts = await (a, b)
    let failed = await calls.count
    check(attempts.0 == nil && attempts.1 == nil && failed == 1, "import: coalesce a temporary page failure")
    let recovered = try await catalog.search(line, pages: pages)
    check(recovered != nil, "import: one failed request cannot trigger a two-failure cooldown")
    _ = try? await catalog.search(queueLine("Blocked"), pages: pages)
    let cached = try await catalog.search(line, pages: pages)
    let total = await calls.count
    check(cached == recovered && total == 3, "import: known pages remain usable during a cooldown")
    let distinct = try await pages.rows(.deezer, "SAMPLE AVAILABLE") { _ in [] }
    check(distinct.isEmpty, "import: a case-sensitive catalog can return different recordings")
}

private func testImportPages(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder)
    let short = queueLine("One Song")
    let long = SongLine(artist: "Sample", title: "One Song", duration: 300)
    let same = SongLine(artist: "SAMPLE", title: "one   song", duration: 200)
    let input = MusicTransfer(name: "Profile", lists: [
        .init(title: "First", key: "first", names: [short, long]),
        .init(title: "Second", key: "second", names: [long, same]),
        .init(title: "", key: nil, names: [short])
    ])
    let calls = CatalogCalls()
    let pages = SongMatcher.Pages()
    let catalog = SongMatcher.Catalog(.deezer) { _ in
        _ = await calls.next()
        try await Task.sleep(for: .milliseconds(5))
        return [queueSong(short.title), OnlineTrack(site: .deezer, id: "long", page: "", title: long.title,
               artist: long.artist, album: "", duration: long.duration, cover: nil)]
    }
    let job = try await db.enqueueImport(input, id: UUID(), kind: .profile)
    let result = try await BulkImport.process(job, in: db, sources: [{ try await catalog.search($0, pages: pages) }])
    let snapshot = try await db.snapshot()
    let count = await calls.count
    check(count == 1 && result.progress.found == 5 && snapshot.tracks.count == 2 && snapshot.favorites.count == 1,
          "import: coalesce identical queries, retain duration-specific matches in every destination")
    let orders = snapshot.playlists.map { list in list.entries.compactMap { snapshot.items[$0.trackID]?.playable?.duration } }
    check(orders.contains([200, 300]) && orders.contains([300, 200]),
          "import: repeated tracks retain each playlist's order")
}

private func testSelectiveProviders(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder)
    let input = MusicTransfer(name: "Profile", lists: [.init(title: "Songs", key: "p", names: [queueLine("Again")])])
    let job = try await db.enqueueImport(input, id: UUID(), kind: .profile)
    let answered = CatalogCalls()
    let pending = CatalogCalls()
    let sources: [SongMatcher.Source] = [
        { _ in _ = await answered.next(); return nil },
        { line in
            switch await pending.next() {
            case 1: throw OnlineFailure.rateLimited
            case 2: throw OnlineFailure.refused(503)
            default: return queueSong(line.title)
            }
        },
        { _ in _ = await answered.next(); throw OnlineFailure.noMatch }
    ]
    let waiting = try await BulkImport.process(job, in: db, sources: sources)
    let saved = try await db.importPacket(waiting)
    check(waiting.progress.phase == .rateLimited && saved.entries.first?.pendingSites == 2,
          "import: remember only the limited site without losing the cooldown")
    let reopened = LibraryDatabase(folder: folder)
    guard let active = try await reopened.setImportPhase(.running, id: job.id) else { throw LibraryFailure.invalid }
    let partial = try await BulkImport.process(active, in: reopened, sources: sources)
    check(partial.progress.incomplete == 1 && partial.progress.missing == 0,
          "import: an isolated service outage after restart cannot become a negative match")
    let retry = try await reopened.retryImport(id: UUID(), incompleteOnly: true)
    let result = try await BulkImport.process(retry, in: reopened, sources: sources)
    let count = await answered.count
    check(result.progress.found == 1 && count == 2, "import: targeted retries skip previously answered catalogs")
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

@MainActor private final class CatalogProgress {
    var phase = ImportPhase.preparing
}

@MainActor private func testArtistPage(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder)
    let names = ["First", "Second", "Third", "Fourth", "Fifth", "First (Live)"]
    let longer = SongLine(artist: "Sample", title: "First", duration: 209)
    let input = MusicTransfer(name: "Profile", lists: [
        .init(title: "Songs", key: "p", names: names.map(queueLine) + [longer])
    ])
    let pages = CatalogCalls()
    let singles = CatalogCalls()
    let job = try await db.enqueueImport(input, id: UUID(), kind: .profile)
    let meter = CatalogProgress()
    do {
        _ = try await BulkImport.process(job, in: db, find: { queueSong($0.title) }, artistPage: { _ in
            if await meter.phase == .running { try await db.setImportPhase(.paused, id: job.id) }
            return names.map { queueSong($0) }
        }, progress: { meter.phase = $0.phase })
        check(false, "import: a pause during the first artist lookup must stop its commit")
    } catch is CancellationError {}
    let paused = try await db.importJob()
    check(paused?.progress.phase == .paused && paused?.progress.done == 0,
          "import: artist lookup publishes running before requests and preserves paused entries")
    guard let active = try await db.setImportPhase(.running, id: job.id) else { throw LibraryFailure.invalid }
    let result = try await BulkImport.process(active, in: db, find: { line in
        _ = await singles.next()
        if line == longer {
            return OnlineTrack(site: .deezer, id: "longer", page: "", title: line.title, artist: line.artist,
                               album: "", duration: line.duration, cover: nil)
        }
        return queueSong(line.title)
    }, artistPage: { _ in
        _ = await pages.next()
        return names.dropLast().map { queueSong($0) } + [queueSong("First (Live)", by: "Someone Else")]
    })
    let pageCount = await pages.count
    let singleCount = await singles.count
    check(pageCount == 1 && singleCount == 2 && result.progress.found == 7,
          "import: a different edition and a different duration both need direct matches")
    let snapshot = try await db.snapshot()
    let saved = snapshot.playlists.first?.entries.compactMap { snapshot.items[$0.trackID]?.playable }
    check(saved?.map(\.title) == names + [longer.title] && saved?.last?.duration == longer.duration,
          "import: grouped and single results retain each version in the original order")
}

private func testRetryEditions(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder)
    let longer = SongLine(artist: "Sample", title: "First", duration: 204)
    let input = MusicTransfer(name: "Profile", lists: [
        .init(title: "Songs", key: "p", names: [queueLine("First"), longer])
    ])
    let job = try await db.enqueueImport(input, id: UUID(), kind: .profile)
    let partial = try await BulkImport.process(job, in: db, find: { line in
        if line == longer { throw OnlineFailure.unavailable }
        return queueSong(line.title)
    })
    check(partial.progress.incomplete == 1, "import: second edition is pending")
    let retry = try await db.retryImport(id: UUID(), incompleteOnly: true)
    let result = try await BulkImport.process(retry, in: db, find: { line in
        OnlineTrack(site: .deezer, id: "longer", page: "", title: line.title, artist: line.artist,
                    album: "", duration: line.duration, cover: nil)
    })
    let saved = try await db.snapshot()
    let durations = saved.playlists.first?.entries.compactMap { saved.items[$0.trackID]?.playable?.duration }
    check(result.progress.retryCount == 0 && durations == [200, 204], "import: retry keeps both close editions")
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
    let next = MusicTransfer(name: "Next", lists: [.init(title: "", key: nil, tracks: [queueSong("Later")])])
    let second = try await db.enqueueImport(next, id: UUID(), kind: .favorites)
    let completed = try await BulkImport.process(second, in: db, find: { _ in throw OnlineFailure.noMatch })
    check(completed.progress.incomplete == 0 && completed.progress.incompleteRetryCount == 1 &&
          completed.progress.retryCount == 2, "import: later successful jobs preserve both retry options")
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
