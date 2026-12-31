import Foundation

func queueSong(_ title: String, by artist: String = "Sample") -> OnlineTrack {
    OnlineTrack(site: .deezer, id: artist + "-" + title, page: "https://example.invalid/", title: title,
                artist: artist, album: "Album", duration: 200, cover: nil)
}

func queueLine(_ title: String) -> SongLine { SongLine(artist: "Sample", title: title, duration: 200) }

func testImportQueue() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("sone-database-tests-import-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try testStreamingImport()
    try await testImportOrdering(root.appendingPathComponent("ordering"))
    try await testImportInterruption(root.appendingPathComponent("interrupt"))
    try await testImportCancellation(root.appendingPathComponent("cancel"))
    try await testImportArtwork(root.appendingPathComponent("artwork"))
    try await testImportRateLimit(root.appendingPathComponent("backoff"))
    try await testCatalogFallback()
    try await testImportCatalog(root)
    try await testImportURLFailures(root.appendingPathComponent("url-errors"))
    try await testImportIndependentBudgets(root.appendingPathComponent("independent"))
    let original = queueLine("Original")
    let symbolic = SongLine(artist: "☆", title: "♡", duration: 200)
    let symbols = queueSong("♡", by: "☆")
    check(SongMatcher.best([symbols], for: symbolic) == symbols, "import: keep literal symbol names")
    let ms = SongLine(artist: "☆", title: "♡", duration: 200.438)
    check(SongMatcher.best([symbols], for: ms) == symbols, "import: XML milliseconds and catalog seconds agree")
    check(SongMatcher.best([queueSong("♡", by: "★")], for: symbolic) == nil,
          "import: two tokenless artists are distinct")
    for suffix in [" (DJ Remix)", " - Slowed", " (Sped Up)", " (Live)", " (Cover)", " (Acoustic)"] {
        let version = queueSong("Original" + suffix)
        check(SongMatcher.best([version], for: original) == nil, "import: reject unexpected " + suffix)
        check(SongMatcher.best([queueSong("Original")], for: queueLine(version.title)) == nil,
              "import: reject missing " + suffix)
        check(SongMatcher.best([version], for: queueLine(version.title)) == version, "import: accept requested " + suffix)
    }
    check(SongMatcher.best([queueSong("Original", by: "Sample Two")], for: original) == nil, "import: distinct artists")
    check(SongMatcher.best([queueSong("Original", by: "Sample Official")], for: original) != nil,
          "import: official channel")
}

private func testStreamingImport() throws {
    let data = Data("""
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0"><dict>
        <key>Playlists</key><array><dict>
        <key>Name</key><string>A &amp; B</string><key>Playlist Items</key>
        <array><dict><key>Track ID</key><integer>9</integer></dict></array>
        </dict></array>
        <key>Tracks</key><dict><key>9</key><dict><key>Track ID</key><integer>9</integer>
        <key>Name</key><string>First</string><key>Artist</key><string>Sample</string>
        <key>Favorite</key><true/><key>Location</key><string>ignored</string>
        </dict></dict></dict></plist>
        """.utf8)
    let input = try MusicTransfer.apple(data)
    check(input.lists.count == 2 && input.lists.last?.title == "A & B", "import: forward XML references")
    let truncated = Data(data.dropLast(12))
    check((try? MusicTransfer.apple(truncated)) == nil, "import: reject truncated XML")
    let oversized = String(repeating: "A", count: 16_385)
    let malformed = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "First", with: oversized)
    check((try? MusicTransfer.apple(Data(malformed.utf8))) == nil, "import: bounded streamed metadata")
    let source = try PropertyListSerialization.propertyList(from: data, format: nil)
    let binary = try PropertyListSerialization.data(fromPropertyList: source, format: .binary, options: 0)
    let binaryInput = try MusicTransfer.apple(binary)
    check(binaryInput.lists.map(\.names) == input.lists.map(\.names), "import: binary plist compatibility")
}

private func testImportArtwork(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder)
    let original = queueSong("First")
    let address = "https://i.scdn.co/image/test"
    let withArtwork = OnlineTrack(
        site: original.site, id: original.id, page: original.page, title: original.title,
        artist: original.artist, album: original.album, duration: original.duration, cover: address
    )
    check(SongMatcher.best([original, withArtwork], for: queueLine("First")) == withArtwork,
          "import: prefer available artwork of the same recording")
    _ = try await db.save(ImportedPlaylist(key: "p", title: "Test", tracks: [original]))
    for candidate in [withArtwork, original] {
        let input = MusicTransfer(name: "Profile", lists: [.init(title: "Test", key: "p", tracks: [candidate])])
        let job = try await db.enqueueImport(input, id: UUID(), kind: .profile)
        _ = try await BulkImport.process(job, in: db, find: { _ in throw OnlineFailure.noMatch })
        let snapshot = try await db.snapshot()
        check(snapshot.tracks.count == 1 && snapshot.tracks.first?.coverURL == address,
              "import: fill and retain existing track artwork")
    }
    let damaged = OnlineTrack(
        site: .deezer, id: "200", page: "", title: "Damaged", artist: "Sample", album: "",
        duration: 200, cover: "https://cdn-images.dzcdn.net/images/cover//250x250-000000-80-0-0.jpg"
    )
    _ = try await db.save(ImportedPlaylist(key: "p", title: "Test", tracks: [damaged]))
    let repair = try await db.songsWithoutCover(except: [], limit: 3)
    check(repair.count == 1 && repair.first?.title == "Damaged", "artwork: detect empty CDN identifiers from backups")
    let items = try await db.snapshot().tracks
    let fallback = "https://i.scdn.co/image/repaired"
    try await db.saveCovers(Dictionary(uniqueKeysWithValues: items.map { ($0.id, fallback) }))
    let reopened = try await LibraryDatabase(folder: folder).snapshot().tracks
    check(reopened.first { $0.title == "First" }?.coverURL == address &&
          reopened.first { $0.title == "Damaged" }?.coverURL == fallback,
          "artwork: repair damaged URLs on disk without overwriting existing album art")
}

private func testImportRateLimit(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder)
    let input = MusicTransfer(name: "Profile", lists: [.init(title: "", key: nil, names: [queueLine("First")])])
    let job = try await db.enqueueImport(input, id: UUID(), kind: .profile)
    let limited = try await BulkImport.process(job, in: db, find: { _ in throw OnlineFailure.rateLimited })
    check(limited.progress.phase == .rateLimited && limited.progress.done == 0 && limited.retryAfter != nil,
          "import: persist rate limiting without a false miss")
    guard let active = try await db.setImportPhase(.running, id: job.id) else { throw LibraryFailure.invalid }
    let next = try await BulkImport.process(active, in: db, find: { _ in throw OnlineFailure.rateLimited })
    check(next.backoff > limited.backoff && next.progress.remaining == 1, "import: increase cooldown, retain queued song")
}

private func testCatalogFallback() async throws {
    let line = queueLine("Fallback")
    let timeout: SongMatcher.Source = { _ in throw URLError(.timedOut) }
    let healthy: SongMatcher.Source = { queueSong($0.title) }
    let found = try await SongMatcher.match(line, using: [timeout, healthy], isOnline: { true })
    check(found == queueSong(line.title), "import: isolated timeout falls back to a healthy catalog")
    do {
        _ = try await SongMatcher.match(line, using: [timeout, healthy], isOnline: { false })
        check(false, "import: a device without connectivity must stop at the first timeout")
    } catch let error as URLError {
        check(error.code == .timedOut, "import: preserve timeout while offline")
    }
    do {
        let offline: SongMatcher.Source = { _ in throw URLError(.notConnectedToInternet) }
        _ = try await SongMatcher.match(line, using: [offline, healthy], isOnline: { true })
        check(false, "import: explicit offline errors stop fallback even before a path update")
    } catch let error as URLError {
        check(error.code == .notConnectedToInternet, "import: keep the original connectivity error")
    }
    do {
        let cancelled: SongMatcher.Source = { _ in throw URLError(.cancelled) }
        _ = try await SongMatcher.match(line, using: [cancelled, healthy])
        check(false, "import: cancellation cannot start another catalog request")
    } catch is CancellationError {}
    do {
        let limited: SongMatcher.Source = { _ in throw OnlineFailure.refused(429) }
        _ = try await SongMatcher.match(line, using: [timeout, limited], isOnline: { true })
        check(false, "import: an earlier timeout must not mask a later cooldown")
    } catch let failure as OnlineFailure {
        check(failure == .refused(429), "import: retain server rate limiting")
    }
}

private func testImportURLFailures(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder)
    let lines = (0...ImportPacket.size).map { queueLine(String($0)) }
    let input = MusicTransfer(name: "Profile", lists: [.init(title: "Test", key: "p", names: lines)])
    var job = try await db.enqueueImport(input, id: UUID(), kind: .profile)
    let malformed: @Sendable (SongLine) async throws -> OnlineTrack = { line in
        if line.title == "0" { throw URLError(.badURL) }
        if line.title == "1" { throw URLError(.cannotParseResponse) }
        if line.title == "2" { throw URLError(.appTransportSecurityRequiresSecureConnection) }
        if line.title == "3" { throw URLError(.serverCertificateUntrusted) }
        if line.title == "4" { throw URLError(.userAuthenticationRequired) }
        if line.title == "5" {
            let timeout: SongMatcher.Source = { _ in throw URLError(.timedOut) }
            let empty: SongMatcher.Source = { _ in nil }
            return try await SongMatcher.match(line, using: [timeout, empty], isOnline: { true })
        }
        return queueSong(line.title)
    }
    for _ in 0..<3 {
        let waiting = try await BulkImport.process(job, in: db, find: malformed)
        check(waiting.progress.phase == .rateLimited && waiting.progress.missing == 1,
              "import: invalid URLs skip the wait while malformed responses receive bounded retries")
        guard let active = try await db.setImportPhase(.running, id: job.id) else { throw LibraryFailure.invalid }
        job = active
    }
    let offline = try await BulkImport.process(job, in: db, find: { _ in throw URLError(.timedOut) })
    check(offline.progress.phase == .offline && offline.progress.missing == 1,
          "import: timeouts still preserve pending entries after catalog retries")
    guard let active = try await db.setImportPhase(.running, id: job.id) else { throw LibraryFailure.invalid }
    job = try await BulkImport.process(active, in: db, find: malformed)
    check(job.progress.phase == .completed && job.progress.done == lines.count && job.progress.retryCount == 6
          && job.progress.missing == 1 && job.progress.incomplete == 5,
          "import: malformed responses, partial timeouts and trust failures cannot block the next packet")
    let retry = try await db.retryImport(id: UUID())
    let final = try await BulkImport.process(retry, in: db, find: { queueSong($0.title) })
    check(final.progress.found == 6 && !final.progress.canRetry, "import: retry only failed catalog entries")
}

private func testImportIndependentBudgets(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder)
    let input = MusicTransfer(name: "Profile", lists: [.init(title: "Test", key: "p", names: ["A", "B"].map(queueLine))])
    var job = try await db.enqueueImport(input, id: UUID(), kind: .profile)
    for _ in 0..<3 {
        _ = try await BulkImport.process(job, in: db, find: { line in
            if line.title == "A" { throw URLError(.cannotParseResponse) }
            throw OnlineFailure.rateLimited
        })
        guard let next = try await db.setImportPhase(.running, id: job.id) else { throw LibraryFailure.invalid }
        job = next
    }
    let reopened = LibraryDatabase(folder: folder)
    let mixed = try await BulkImport.process(job, in: reopened, find: { _ in throw URLError(.badServerResponse) })
    check(mixed.progress.phase == .rateLimited && mixed.progress.incomplete == 1 && mixed.progress.missing == 0
          && mixed.progress.remaining == 1,
          "import: only the entry with three malformed responses exhausts its retries after relaunch")
    guard let active = try await reopened.setImportPhase(.running, id: job.id) else { throw LibraryFailure.invalid }
    let result = try await BulkImport.process(active, in: reopened, find: { queueSong($0.title) })
    check(result.progress.found == 1 && result.progress.retryCount == 1,
          "import: a server cooldown does not consume another entry's retry budget")
}

private func testImportOrdering(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder)
    let before = try await db.save(ImportedPlaylist(key: "p", title: "Kept", tracks: [queueSong("B"), queueSong("X")]))
    let songs = ["A", "B", "C", "A"].map(queueLine)
    let input = MusicTransfer(name: "Profile", lists: [
        .init(title: "Incoming", key: "p", names: songs),
        .init(title: "", key: nil, names: songs)
    ])
    let job = try await db.enqueueImport(input, id: UUID(), kind: .profile)
    let initial = try await BulkImport.process(job, in: db, find: { line in
        if line.title == "A" { throw OnlineFailure.noMatch }
        return queueSong(line.title + " (Official Audio)")
    })
    check(initial.progress.phase == .completed && initial.progress.done == 8 && initial.progress.missing == 4,
          "import: every source position counted once")
    check(initial.searches == 2 && initial.progress.canRetry, "import: coalesce repeats including definitive misses")
    let reopened = LibraryDatabase(folder: folder)
    let retry = try await reopened.retryImport(id: UUID())
    let final = try await BulkImport.process(retry, in: reopened, find: { queueSong($0.title) })
    check(final.searches == 1 && final.progress.done == 4 && !final.progress.canRetry, "import: retry only sparse misses")
    let result = try await reopened.snapshot()
    guard let playlist = result.playlists.first else { throw LibraryFailure.invalid }
    let names = playlist.entries.compactMap { result.items[$0.trackID]?.title }
    check(playlist.id == before.playlistID && playlist.title == "Kept", "import: preserve playlist identity and title")
    check(names == ["B", "X", "A", "C (Official Audio)"], "import: preserve preexisting order and fill holes")
    check(result.favorites.compactMap { result.items[$0]?.title } == ["A", "B", "C (Official Audio)"],
          "import: restore original favorite order")
    let repeated = try await reopened.enqueueImport(input, id: UUID(), kind: .profile)
    let warm = try await BulkImport.process(repeated, in: reopened, find: { _ in throw OnlineFailure.noMatch })
    check(warm.searches == 0 && warm.cacheHits == 8 && warm.added == 0 && warm.favorites == 0,
          "import: persistent mappings survive alternate catalog spelling")
}

@MainActor
private func testImportInterruption(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder)
    let input = MusicTransfer(name: "Profile", lists: [.init(title: "Test", key: "p", names: ["A", "B", "C"].map(queueLine))])
    let job = try await db.enqueueImport(input, id: UUID(), kind: .profile)
    let packet = try await db.importPacket(job)
    let interrupted = try await BulkImport.process(job, in: db, find: { line in
        if line.title == "B" { throw URLError(.networkConnectionLost) }
        return queueSong(line.title)
    })
    check(interrupted.progress.phase == .offline && interrupted.progress.done == 2, "import: offline is not a miss")
    try await db.setImportPhase(.paused, id: job.id)
    let reopened = LibraryDatabase(folder: folder)
    let saved = try await reopened.importJob()
    check(saved?.progress.phase == .paused && saved?.progress.done == 2, "import: durable manual pause")
    guard let active = try await reopened.setImportPhase(.running, id: job.id) else { throw LibraryFailure.invalid }
    do {
        _ = try await reopened.commitImport(job, packet: packet, answers: [.missing], searches: 1)
        check(false, "import: reject stale checkpoint")
    } catch is CancellationError {}
    var updates: [ImportProgress] = []
    let resumed = try await BulkImport.process(active, in: reopened, find: { queueSong($0.title) },
                                               progress: { updates.append($0) })
    check(updates.first?.phase == .running && updates.first?.done == 2,
          "import: resume publishes the running checkpoint before the next batch")
    check(resumed.searches == 4 && resumed.progress.done == 3, "import: only the interrupted request is repeated")
    let result = try await reopened.snapshot()
    let names = result.playlists.first?.entries.compactMap { result.items[$0.trackID]?.title }
    check(names == ["A", "B", "C"], "import: restore the interrupted song between already saved tracks")
}

private func testImportCancellation(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder)
    let songs = (0...ImportPacket.size).map { queueSong(String($0)) }
    let input = MusicTransfer(name: "Profile", lists: [.init(title: "Test", key: "p", tracks: songs)])
    let job = try await db.enqueueImport(input, id: UUID(), kind: .playlist)
    let first = try await db.importPacket(job)
    let partial = try await db.commitImport(job, packet: first, answers: songs.prefix(ImportPacket.size).map(ImportAnswer.online),
                                            searches: 0)
    try await db.setImportPhase(.cancelled, id: job.id)
    let cancelled = try await db.setImportPhase(.running, id: job.id)
    check(cancelled?.progress.phase == .cancelled, "import: explicit cancellation is terminal")
    let after = try await db.snapshot()
    check(after.playlists.first?.entries.count == ImportPacket.size, "import: retain committed songs after cancellation")
    let replacement = try await db.enqueueImport(input, id: UUID(), kind: .profile)
    if let id = partial.playlistID { try await db.deletePlaylist(id) }
    let final = try await BulkImport.process(replacement, in: db, find: { _ in throw OnlineFailure.noMatch })
    let deleted = try await db.snapshot()
    check(final.searches == 0 && deleted.playlists.isEmpty, "import: never recreate a target deleted during an import")
}
