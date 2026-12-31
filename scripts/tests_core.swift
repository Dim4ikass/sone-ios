// The parts of the app that work without being seen: requests, repairs, the cache for Wi-Fi, the log and the transitions.
// Built and started together with tests.swift.
import Foundation

func testCore() async throws {
    try await testCoverPriority()
    testLogBuffer()
    testLogPrivacy()
    try testLogOnDisk()
    testBackoff()
    testAudioRanges()
    testStreamingPieces()
    try await testParallelRequests()
    try await testRetries()
    try await testCancelledRequests()
    testRepairLimits()
    testReplacements()
    testAutoCache()
    await testFavoritePreference()
    testTransitions()
    testSkipTargets()
    testPendingSmartShuffle()
    testLargeSmartShuffle()
    try await testPausedDeck()
}

private func testLargeSmartShuffle() {
    let rows: [SmartShuffle.Item] = (0..<22_723).map { i in
        let artist = i.isMultiple(of: 2) ? "main" : String(i)
        return SmartShuffle.Item(position: i, plays: i % 7, lastPlayed: nil, artist: artist)
    }
    let order = SmartShuffle.arrange(rows, first: 6, now: 0)
    check(order.first == 6 && order.sorted() == Array(rows.indices), "shuffle: every queue occurrence exactly once")
    let separated = zip(order, order.dropFirst()).allSatisfy { rows[$0.0].artist != rows[$0.1].artist }
    check(separated, "shuffle: maintain majority separation for a library-sized queue")
    let same = rows.prefix(21).filter { $0.artist == "main" }
    check(SmartShuffle.arrange(same, first: nil, now: 0).sorted() == same.map(\.position),
          "shuffle: a single artist plays to the end")
    let priority = [1, 0, 2].map { SmartShuffle.Item(position: $0, plays: $0, lastPlayed: nil, artist: String($0)) }
    check(SmartShuffle.arrange(priority, first: nil, now: 0) == [0, 1, 2], "shuffle: best eligible rank first")
}

private func testPendingSmartShuffle() {
    let tracks = (0..<4).map { song($0, cover: nil) }
    let queue = PlaybackQueue(list: tracks, positions: [0, 1, 2, 3], current: 0, shuffle: .smart, repeatMode: .off)
    let result = [0, 3, 2, 1]
    var changed = queue
    changed.move(to: 1)
    check(changed.applySmartOrder(result, layout: queue.layoutID, revision: queue.revision)
          && changed.positions == [0, 1, 3, 2] && changed.index == 1,
          "shuffle: a late answer reorders only upcoming songs after a skip")
    changed = queue
    changed.insertNext(tracks[2])
    check(!changed.applySmartOrder(result, layout: queue.layoutID, revision: queue.revision)
          && changed[1] == tracks[2], "shuffle: a late answer cannot override play next")
    changed = queue
    changed.show(covers: [tracks[0].id: "new"])
    check(changed.applySmartOrder(result, layout: queue.layoutID, revision: queue.revision)
          && changed.positions == result, "shuffle: artwork updates preserve the pending order")
}

private func testSkipTargets() {
    let first = song(1, cover: nil)
    let second = song(2, cover: nil)
    let changed = Track(id: second.id, source: first.source, title: second.title,
                        artist: nil, duration: second.duration, coverName: nil)
    var queue = PlaybackQueue()
    queue.start([first, second, second], at: 0)
    check(queue.canUsePrepared(song(2, cover: "new"), at: 1), "skip: a newer cover keeps the prepared source")
    check(!queue.canUsePrepared(second, at: 2), "skip: a later duplicate is a different occurrence")
    check(!queue.canUsePrepared(changed, at: 1), "skip: a replaced source is not reusable")
    queue.repeatMode = .one
    check(!queue.canUsePrepared(second, at: 1), "skip: repeat-one prepares a different target")
    queue.repeatMode = .off
    var details = SkipCoalescer()
    for step in 0..<10 {
        let target = step.isMultiple(of: 2) ? 1 : 0
        let action = details.tap(at: Double(step) * 0.1)
        queue.move(to: target, isBack: target == 0)
        check(queue.current == (target == 1 ? second : first) && action == (step == 0 ? .now : .later),
              "skip: reverse immediately while coalescing details")
    }
}

private func testCoverPriority() async throws {
    let tracks = (0..<4).map { index in
        Track(id: String(index), source: .online(OnlineReference(site: .deezer, id: String(index))),
              title: "Test", artist: nil, duration: 1, coverName: nil, coverURL: "https://i.scdn.co/image/\(index)")
    }
    let key = CoverComposition(tracks, size: .row)?.key
    check(key != nil && CoverComposition(tracks, size: .card)?.key == key, "artwork: same ordered images share one identity")
    check(CoverComposition(Array(tracks.reversed()), size: .row)?.key != key, "artwork: a reordered collage cannot reuse stale pixels")
    check(CoverComposition(Array(tracks.dropLast()), size: .row) == nil, "artwork: incomplete collage is never cached")

    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("sone-database-tests-art-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let library = LibraryDatabase(folder: folder)
    let songs = tracks.map { song in
        OnlineTrack(site: .deezer, id: song.id, page: "https://example.invalid/", title: song.title,
                    artist: "", album: "", duration: song.duration, cover: nil)
    }
    _ = try await library.save(ImportedPlaylist(key: "p", title: "Test", tracks: songs))
    let snapshot = try await library.snapshot()
    guard let oldest = snapshot.playlists.first?.entries.first?.trackID else { throw LibraryFailure.invalid }
    guard let track = snapshot.items[oldest]?.playable else { throw LibraryFailure.invalid }
    let session = ListeningSession(track: track, startedAt: Date(timeIntervalSince1970: 123), seconds: 4)
    try await library.record(session)
    let stats = try await library.playStatistics([oldest, "missing", oldest])
    check(stats.count == 3 && stats[0].plays == 1 && stats[1].plays == 0 && stats[2].lastPlayed == 123,
          "shuffle: preserve missing and repeated IDs without inflating play counts")
    let urgent = try await library.songsWithoutCover(except: [], limit: 1, priority: [oldest])
    let tried = try await library.songsWithoutCover(except: [oldest], limit: 1, priority: [oldest])
    check(urgent.first?.id == oldest && tried.isEmpty, "artwork: visible missing cover promoted once before newer imports")
}

// The Windows player-node stub has no render clock. Exercise the fallback used
// while hardware is paused, including a stream whose source is still opening.
@MainActor
private func testPausedDeck() async throws {
    // Windows uptime can stay unchanged across a 2 ms sleep. Observe an actual
    // tick on both sides of pause so the freeze assertion cannot pass vacuously.
    func waitForTick() async throws {
        let start = ProcessInfo.processInfo.systemUptime
        for _ in 0..<50 {
            try await Task.sleep(for: .milliseconds(5))
            if ProcessInfo.processInfo.systemUptime > start { return }
        }
        check(false, "pause: the fallback clock must advance during the test")
    }

    let deck = PlaybackDeck(bus: 0)
    deck.play()
    try await waitForTick()
    deck.pause()
    let position = deck.elapsed
    try await waitForTick()
    check(position > 0 && deck.elapsed == position, "pause: elapsed stays frozen without a render clock")
    deck.play()
    check(deck.elapsed >= position, "resume: deck keeps the paused sample position")
    deck.pause()
    check(deck.elapsed >= position, "pause: a second pause keeps the same timeline")
    check(PlaybackState.preparing.seekTarget(129, duration: 261, hasSource: false) == 129,
          "seek: keep a pending target while opening the network source")
    check(PlaybackState.preparing.seekTarget(151, duration: 261, hasSource: true) == 151,
          "seek: new target while priming buffers")
    check(PlaybackState.paused.seekTarget(300, duration: 261, hasSource: false) == 261,
          "seek: a restored track stays within duration")
    check(PlaybackState.playing.seekTarget(.nan, duration: 261, hasSource: true) == nil,
          "seek: never pass a non-finite target to Core Audio")
}

// MARK: - Diagnostic log

private func entry(_ number: Int) -> LogEntry {
    LogEntry(date: Date(timeIntervalSince1970: Double(number)), level: .warning, module: .network, message: "\(number)")
}

private func testLogBuffer() {
    var buffer = LogBuffer()
    for number in 0..<750 { buffer.append(entry(number)) }
    check(buffer.entries.count == 300, "log: 750 entries leave 300")
    check(buffer.entries.map(\.message) == (450..<750).map(String.init), "log: the newest entries stay, in their order")

    var same = LogBuffer()
    for _ in 0..<40 { same.append(entry(7)) }
    same.append(entry(8))
    check(same.entries.count == 2 && same.entries.first?.times == 40, "log: a repeated entry is counted and does not push out others")

    let copy = try? JSONDecoder().decode(LogBuffer.self, from: JSONEncoder().encode(buffer))
    check(copy == buffer, "log: survives writing and reading")
    let long = try? JSONDecoder().decode(LogBuffer.self, from: JSONEncoder().encode(["entries": (0..<900).map(entry)]))
    check(long?.entries.count == 300 && long?.entries.last?.message == "899", "log: a file with too many entries is cut")
}

private func testLogPrivacy() {
    let secrets = [
        "GET https://api-v2.soundcloud.com/tracks?client_id=abcdefghijklmnopqrstuvwxyz012345 failed": "client_id",
        "open /var/mobile/Containers/Data/Application/1B2C/Library/Application Support/My Songs/a.m4a": "My Songs",
        "open C:\\Users\\Name\\Music\\a.mp3": "Name",
        "file:///private/var/mobile/Name/a.mp3 is damaged": "Name",
        "visitor CgtabcdefghijklmnopqrstuvwxYZ0123 refused": "Cgtabc",
        "token=abc refused": "abc",
        "mail of name@example.com": "name@"
    ]
    for (text, secret) in secrets { check(!DiagnosticLog.clean(text).contains(secret), "log: hides \(secret)") }
    check(DiagnosticLog.clean(Array(secrets.keys).first { $0.hasPrefix("GET") } ?? "").contains("api-v2.soundcloud.com"), "log: the server stays readable")
    check(DiagnosticLog.clean("youtube:dQw4w9WgXcQ refused(403)") == "youtube:dQw4w9WgXcQ refused(403)", "log: a plain message stays as it is")
    check(DiagnosticLog.describe(OnlineFailure.refused(403)) == "refused(403)", "log: status of a server")
    check(DiagnosticLog.describe(URLError(.timedOut)) == "URLError -1001", "log: number of a network error")
}

private func testLogOnDisk() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("sone-log-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("log.json")
    let log = DiagnosticLog(file: file)
    DispatchQueue.concurrentPerform(iterations: 500) { log.add(.error, .player, "message \($0)") }
    log.flush()
    let next = DiagnosticLog(file: file)
    check(log.count == 300 && next.count == 300 && next.text() == log.text(), "log: comes back after a restart, written from many threads")
    check(next.text().contains("ERROR player message"), "log: level, module and message in one line")
    let report = next.export().flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    check(report?.hasPrefix("Sone ") == true && report?.contains(next.text()) == true, "log: the file for sharing holds all of it")
    next.clear()
    check(next.export() == nil, "log: an empty one is not shared")
    check(next.count == 0 && DiagnosticLog(file: file).count == 0, "log: cleared for good")
    try Data("{".utf8).write(to: file)
    check(DiagnosticLog(file: file).count == 0, "log: a damaged file is an empty log")
}

// MARK: - Limits for requests

private func testStreamingPieces() {
    let chunk: Int64 = 256 * 1024
    for size in [1, chunk / 2, chunk, chunk + 1, chunk * 3 / 2, chunk * 8 + 123] {
        for fast in [false, true] {
            let layout = GrowingFile.Layout(size: size, fastStart: fast)
            check(layout.range(of: 0).count == Int(fast && size > chunk ? chunk / 2 : min(size, chunk)),
                  "stream: initial bytes match the network policy")
            var offset: Int64 = 0
            for index in 0..<layout.count {
                let part = layout.range(of: index)
                check(part.lowerBound == offset && !part.isEmpty, "stream: contiguous pieces")
                check(layout.piece(at: offset) == index && layout.piece(at: part.upperBound - 1) == index,
                      "stream: seeks at either boundary map to the right piece")
                offset = part.upperBound
            }
            check(offset == size, "stream: last piece ends exactly at EOF")
        }
    }
}

private func testAudioRanges() {
    let length = Int64(7 * 3600) * 192_000
    var ranges: [Range<Int64>] = []
    var completions: [Bool] = []
    Voice.segments(length: length, from: 12.75) { offset, count, last in
        ranges.append(offset..<(offset + Int64(count)))
        completions.append(last)
    }
    let split = 12 + Int64(UInt32.max)
    check(ranges == [12..<split, split..<length] && completions == [false, true],
          "audio: long high-resolution files schedule contiguous segments and finish only once")
    Voice.segments(length: 80, from: .infinity) { offset, count, last in
        check(offset == 0 && count == 80 && last, "audio: invalid start falls back to one full segment")
    }
    let range: Range<Int64> = 10..<20
    check(HTTP.contentSize("bytes 10-19/30", for: range, count: 10) == 30, "audio: exact range")
    check(HTTP.contentSize("Bytes  10-16/17", for: range, count: 7) == 17, "audio: last partial range")
    check(HTTP.contentSize("bytes 0-9/30", for: range, count: 10) == nil, "audio: wrong offset with same length")
    check(HTTP.contentSize("bytes 10-19/30", for: range, count: 8) == nil, "audio: truncated response")
    check(HTTP.contentSize("bytes 10-19/*", for: range, count: 10) == nil, "audio: missing size")
}

private func testBackoff() {
    let steps = (1...7).map { RequestLimiter.backoff(attempt: $0, jitter: 0) }
    check(steps.prefix(4) == [.seconds(1), .seconds(2), .seconds(4), .seconds(8)], "limiter: every wait is twice as long")
    check(steps.last == .seconds(30), "limiter: no wait is longer than 30 s")
    check(RequestLimiter.backoff(attempt: 2, jitter: 1) == .milliseconds(2500), "limiter: at most a quarter is random")

    func attempts(_ error: Error, _ isBulk: Bool) -> Int { RequestLimiter.attempts(after: error, isBulk: isBulk) }
    check([OnlineFailure.rateLimited, .refused(500), .refused(503)].allSatisfy { attempts($0, false) > 1 && attempts($0, true) > attempts($0, false) },
          "limiter: 429 and 5xx are tried again, more often in long lists")
    check(attempts(URLError(.timedOut), false) > 1, "limiter: a timeout is tried again")
    check([OnlineFailure.refused(403), .refused(404), .unavailable, .noMatch].allSatisfy { attempts($0, true) == 1 } && attempts(CancellationError(), true) == 1,
          "limiter: a clear answer is final")

    let hosts: [(String, RequestLimiter.Provider?)] = [
        ("https://www.youtube.com/youtubei/v1/search", .youtube), ("https://api.deezer.com/search", .deezer),
        ("https://api-v2.soundcloud.com/resolve", .soundcloud), ("https://soundcloud.com/", .soundcloud),
        ("https://rr1.googlevideo.com/videoplayback", nil), ("https://notyoutube.com/", nil), ("https://lrclib.net/api", nil)
    ]
    check(hosts.allSatisfy { RequestLimiter.Provider(URL(string: $0.0)) == $0.1 }, "limiter: knows its servers and leaves audio alone")
}

/// Counts what runs at the same time and when it starts.
private actor Meter {
    private(set) var peak = 0
    private(set) var starts: [ContinuousClock.Instant] = []
    private(set) var order: [String] = []
    private var running = 0

    func begin(_ name: String = "") {
        running += 1
        peak = max(peak, running)
        starts.append(.now)
        order.append(name)
    }

    func end() { running -= 1 }

    func work(_ name: String = "", for time: Duration = .milliseconds(10)) async throws {
        begin(name)
        try? await Task.sleep(for: time)
        end()
    }
}

private func limiter(parallel: Int, interval: Duration = .zero, unit: Duration = .milliseconds(1)) -> RequestLimiter {
    RequestLimiter(policy: { _ in .init(parallel: parallel, bulkInterval: interval) }, unit: unit, log: { _, _ in })
}

private func testParallelRequests() async throws {
    let requests = limiter(parallel: 3)
    let (tapped, bulk, other) = (Meter(), Meter(), Meter())
    try await withThrowingTaskGroup(of: Void.self) { group in
        for _ in 0..<40 {
            group.addTask { try await requests.run(.youtube, isBulk: false) { try await tapped.work() } }
        }
        try await group.waitForAll()
        for _ in 0..<20 {
            group.addTask { try await requests.run(.youtube, isBulk: true) { try await bulk.work() } }
            group.addTask { try await requests.run(.deezer, isBulk: false) { try await other.work() } }
        }
        try await group.waitForAll()
    }
    let peaks = await [tapped.peak, bulk.peak, other.peak]
    check(peaks == [3, 2, 3], "limiter: 3 at a time, long lists leave one place free, servers do not share, was \(peaks)")

    // A tap must not wait behind a long list.
    let single = limiter(parallel: 1)
    let line = Meter()
    try await withThrowingTaskGroup(of: Void.self) { group in
        group.addTask { try await single.run(.deezer, isBulk: true) { try await line.work("first", for: .milliseconds(120)) } }
        try await Task.sleep(for: .milliseconds(40))
        for _ in 0..<3 { group.addTask { try await single.run(.deezer, isBulk: true) { try await line.work("bulk") } } }
        try await Task.sleep(for: .milliseconds(40))
        group.addTask { try await single.run(.deezer, isBulk: false) { try await line.work("tap") } }
        try await group.waitForAll()
    }
    let order = await line.order
    check(order == ["first", "tap", "bulk", "bulk", "bulk"], "limiter: a tap overtakes a list, was \(order)")

    let paced = limiter(parallel: 8, interval: .milliseconds(30))
    let pace = Meter()
    try await withThrowingTaskGroup(of: Void.self) { group in
        for _ in 0..<6 { group.addTask { try await paced.run(.soundcloud, isBulk: true) { try await pace.work(for: .zero) } } }
        try await group.waitForAll()
    }
    let starts = await pace.starts.sorted()
    check(starts.count == 6 && starts[5] - starts[0] >= .milliseconds(140), "limiter: requests of a list keep their distance")
    let isInherited = await RequestLimiter.$isBulk.withValue(true) { await Task { RequestLimiter.isBulk }.value }
    check(isInherited && !RequestLimiter.isBulk, "limiter: everything below a long list counts as part of it")
}

private actor Counter {
    private(set) var count = 0
    func next() -> Int { count += 1; return count }
}

private func testRetries() async throws {
    let epoch = Date(timeIntervalSince1970: 0)
    check(RequestLimiter.retryAfter(" 120 ") == .seconds(120), "Retry-After seconds")
    check(RequestLimiter.retryAfter("Thu, 01 Jan 1970 00:01:00 GMT", now: epoch) == .seconds(60), "Retry-After HTTP date")
    check(RequestLimiter.retryAfter("-1") == nil && RequestLimiter.retryAfter("bad") == nil, "Invalid Retry-After")
    let key = "test.retryAfter." + UUID().uuidString
    defer { UserDefaults.standard.removeObject(forKey: key + ".deezer") }
    let initialLimiter = RequestLimiter(limitKey: key)
    let before = ContinuousClock.now
    await initialLimiter.deferRequests(to: .deezer, for: .milliseconds(150))
    await initialLimiter.deferRequests(to: .deezer, for: .milliseconds(5))
    let restored = RequestLimiter(limitKey: key)
    try await restored.run(.deezer, isBulk: true) {}
    check(before.duration(to: .now) >= .milliseconds(140), "Retry-After survives limiter recreation")
    let requests = limiter(parallel: 2)
    let twice = Counter()
    let answer = try await requests.run(.youtube, isBulk: false) { () -> String in
        guard await twice.next() > 2 else { throw OnlineFailure.rateLimited }
        return "ok"
    }
    check(answer == "ok", "limiter: goes on after two refusals")

    for (error, isBulk) in [(OnlineFailure.rateLimited as Error, true), (OnlineFailure.refused(502), false), (OnlineFailure.refused(404), true)] {
        let counter = Counter()
        var problem: Error?
        do { try await requests.run(.youtube, isBulk: isBulk) { _ = await counter.next(); throw error } } catch { problem = error }
        let count = await counter.count
        check(count == RequestLimiter.attempts(after: error, isBulk: isBulk) && problem as? OnlineFailure == error as? OnlineFailure,
              "limiter: gives up on \(error) after \(count)")
    }

    // One refusal holds back everybody at this server.
    let paused = limiter(parallel: 4, unit: .milliseconds(100))
    let first = Counter()
    let start = ContinuousClock.now
    async let refused: Void = paused.run(.deezer, isBulk: false) { if await first.next() == 1 { throw OnlineFailure.rateLimited } }
    try await Task.sleep(for: .milliseconds(30))
    let late = try await paused.run(.deezer, isBulk: false) { ContinuousClock.now }
    try await refused
    check(late - start >= .milliseconds(90), "limiter: after a 429 the others wait too")
}

private func testCancelledRequests() async throws {
    let requests = limiter(parallel: 1)
    let blocker = Task { try await requests.run(.youtube, isBulk: false) { try await Task.sleep(for: .milliseconds(80)) } }
    try await Task.sleep(for: .milliseconds(20))
    let counter = Counter()
    let waiting = Task { try await requests.run(.youtube, isBulk: false) { await counter.next() } }
    try await Task.sleep(for: .milliseconds(20))
    waiting.cancel()
    let result = await waiting.result
    try await blocker.value
    let after = try await requests.run(.youtube, isBulk: false) { await counter.next() }
    check((try? result.get()) == nil && after == 1, "limiter: a cancelled request leaves the line and blocks nobody")
}

// MARK: - Repairs

private func testRepairLimits() {
    let lost = URLError(.networkConnectionLost)
    check((0...3).compactMap { LinkRepair.reconnectDelay(after: lost, attempt: $0) } == [650, 2000, 5000],
          "stream: reconnects with a finite budget")
    check(LinkRepair.reconnectDelay(after: URLError(.cancelled), attempt: 0) == nil &&
          LinkRepair.reconnectDelay(after: OnlineFailure.rateLimited, attempt: 0) == nil &&
          LinkRepair.reconnectDelay(after: OnlineFailure.refused(403), attempt: 0) == nil,
          "stream: no reconnect for cancellation, rate limits or an expired link")
    var limits = RepairLimits()
    check((0..<5).map { _ in limits.mayRepair("a") } == [true, true, false, false, false], "repair: twice for one song, then never again")
    check(limits.mayRepair("b"), "repair: another song has its own attempts")

    check((0..<5).map { _ in limits.maySkip() } == [true, true, true, false, false], "repair: three broken songs in a row end the search")
    limits.didPlay()
    check(limits.maySkip(), "repair: a song that plays allows to skip again")

    check([OnlineFailure.refused(403), .refused(404), .refused(410), .unavailable, .noMatch, .unexpected].allSatisfy(LinkRepair.isBroken),
          "repair: expired, deleted and private songs")
    check(LinkRepair.isBroken(PlaybackError.unreadableSource), "repair: audio that cannot be decoded")
    let others: [Error] = [OnlineFailure.rateLimited, OnlineFailure.refused(503), URLError(.notConnectedToInternet), PlaybackError.session, CancellationError()]
    check(!others.contains(where: LinkRepair.isBroken), "repair: a busy server or a lost connection says nothing about the song")
}

private func testReplacements() {
    func upload(_ id: String, _ artist: String, _ title: String, _ duration: TimeInterval) -> OnlineTrack {
        OnlineTrack(youtube: id, title: title, channel: artist, duration: duration)
    }
    let broken = Track(id: "1", source: .online(OnlineReference(site: .youtube, id: "own")), title: "Группа крови", artist: "Кино", duration: 285, coverName: nil)
    let found = [
        upload("own", "Кино", "Группа крови", 285), upload("other", "Кино", "Звезда по имени Солнце", 285),
        upload("long", "Кино", "Группа крови", 320), upload("far", "Кино - Topic", "Группа крови", 307), upload("near", "Кино", "Группа крови", 283)
    ]
    let pages = { (tracks: [OnlineTrack]) in tracks.map(\.id) }
    check(pages(LinkRepair.candidates(found, for: broken, refused: [])) == ["near", "far"], "repair: same song within 25 s, never the broken one")
    check(pages(LinkRepair.candidates(found, for: broken, refused: [found[4].page])) == ["far"], "repair: no page is tried twice")
    let endless = Track(id: "2", source: broken.source, title: broken.title, artist: broken.artist, duration: 0, coverName: nil)
    check(LinkRepair.candidates(found, for: endless, refused: []).count == 3, "repair: an unknown length excludes nothing")
}

// MARK: - Cache for Wi-Fi

@MainActor
private func testFavoritePreference() {
    let suite = "SoneOfflineTest-" + UUID().uuidString
    guard let defaults = UserDefaults(suiteName: suite) else {
        check(false, "offline favorites: isolated defaults")
        return
    }
    defer { defaults.removePersistentDomain(forName: suite) }
    let service = AutoCacheService(defaults: defaults)
    check(!service.saveFavorites, "offline favorites: off until requested")
    service.saveFavorites = true
    let restored = AutoCacheService(defaults: defaults)
    check(restored.saveFavorites && !restored.isOn, "offline favorites: independent from temporary cache")
    restored.reset()
    check(!AutoCacheService(defaults: defaults).saveFavorites, "offline favorites: reset forgets the preference")
}

private func testAutoCache() {
    let songs = (0..<4).map { song($0, cover: nil) }
    var queue = PlaybackQueue()
    queue.start(songs, at: 0, isMix: true)
    check(queue.isMix, "mix: feedback can skip a recommended song")
    queue.start(songs, at: 0)
    check(!queue.isMix, "mix: the same songs in a manual playlist must keep playing")
    let size = AutoCachePlan.size(of: songs[0])
    var plan = AutoCachePlan(limit: size * 100, used: 0, isOnWiFi: true)
    for duration in [1e15, Double.greatestFiniteMagnitude] {
        let large = Track(id: "long", source: songs[0].source, title: "", artist: nil, duration: duration, coverName: nil)
        check(AutoCachePlan.size(of: large) == .max && plan.next(of: [large] + songs, without: []) == .load(songs[0]),
              "auto cache: an overflowing estimate cannot prevent the next song from loading")
    }
    check(plan.next(of: songs, without: []) == .load(songs[0]), "auto cache: begins with the first song")
    check(plan.next(of: songs, without: ["deezer:0", "deezer:1"]) == .load(songs[2]), "auto cache: leaves out what is there")
    check(plan.next(of: songs, without: Set((0..<4).map { "deezer:\($0)" })) == .done, "auto cache: ends with the last song")
    check(plan.next(of: [], without: []) == .done, "auto cache: no songs, nothing to do")

    plan.isOnWiFi = false
    check(plan.next(of: songs, without: []) == .waitForWiFi, "auto cache: never without Wi-Fi")
    plan.isOnWiFi = true
    check(plan.next(of: songs, without: []) == .load(songs[0]), "auto cache: goes on when Wi-Fi is back")

    plan.used = size * 90
    check(plan.next(of: songs, without: []) == .full, "auto cache: stops before the cache would delete older songs")
    plan.used = size * 89
    check(plan.next(of: songs, without: []) == .load(songs[0]), "auto cache: uses the room that is left")
    let mix = Track(id: "9", source: .online(OnlineReference(site: .youtube, id: "9")), title: "", artist: nil, duration: 200 * 50, coverName: nil)
    check(plan.next(of: [mix] + songs, without: []) == .load(songs[0]), "auto cache: a long mix does not block the songs behind it")
    let file = Track(id: "8", source: .file(URL(fileURLWithPath: "a.mp3")), title: "", artist: nil, duration: 200, coverName: nil)
    check(plan.next(of: [file], without: []) == .done, "auto cache: files of the user are there already")
    plan.limit = 0
    check(plan.next(of: songs, without: []) == .full, "auto cache: a cache without room stays empty")
}

// MARK: - Transitions

private func testTransitions() {
    for value in [Double(Int.max), Double.greatestFiniteMagnitude, .infinity, .nan, -1] {
        check(value.playbackText == "0:00", "clock: invalid duration has a safe fallback")
    }
    check(TimeInterval(3723.9).playbackText == "1:02:03", "clock: fractional seconds are truncated")
    let lengths = [-1, 0, 0.3, 0.5, 1, 2.4, 5, 10, 60, .nan].map(PlaybackEnhancements.crossfade)
    check(lengths == [0, 0, 1, 1, 1, 2, 5, 10, 10, 0], "crossfade: whole seconds from 1 to 10, or none, was \(lengths)")
    check(PlaybackEnhancements().gapless && PlaybackEnhancements().crossfade == 0, "gapless is on and the crossfade off at first")
    check(PlaybackEnhancements(gapless: true).joinsTracks && PlaybackEnhancements(crossfade: 3, gapless: false).joinsTracks
        && !PlaybackEnhancements(gapless: false).joinsTracks, "either of them prepares the next track")

    func fade(_ length: Double, _ from: Double, _ to: Double, _ left: Double, same: Bool = false) -> Double {
        TransitionTiming.fade(length, from: from, to: to, left: left, isSameTrack: same)
    }
    check(fade(10, 200, 200, 12) == 10, "crossfade: full length between two songs")
    check(fade(10, 8, 200, 12) == 4 && fade(10, 200, 6, 12) == 3, "crossfade: at most half of a short song")
    check(fade(10, 200, 200, 2.5) == 2.5, "crossfade: a late one ends with the song")
    check(fade(10, 200, 200, 12, same: true) == 0, "crossfade: a repeated song does not blend into itself")
    check(fade(0, 200, 200, 2) == 0, "gapless: no fade")

    check(TransitionTiming.levels(at: 0) == (0, 1) && TransitionTiming.levels(at: 2) == TransitionTiming.levels(at: 1), "crossfade: from one song to the other")
    check(stride(from: 0, through: 1, by: 0.05).allSatisfy {
        let (rise, fall) = TransitionTiming.levels(at: $0)
        return abs(rise * rise + fall * fall - 1) < 1e-9
    }, "crossfade: equally loud all the time")

    check(TransitionTiming.isTimeToOpen(left: 60, isOnline: true) && !TransitionTiming.isTimeToOpen(left: 61, isOnline: true)
        && TransitionTiming.isTimeToOpen(left: 10, isOnline: false) && !TransitionTiming.isTimeToOpen(left: 11, isOnline: false),
          "the next song is opened in time, one from the internet earlier")
    check(TransitionTiming.end(estimated: 200, decoded: nil, fade: 0) == 200, "gapless: a file knows its end")
    check(TransitionTiming.end(estimated: 200, decoded: (199.2, false), fade: 0) == nil, "gapless: a stream has to be decoded first")
    check(TransitionTiming.end(estimated: 200, decoded: (199.2, true), fade: 0) == 199.2, "gapless: then its last sample counts")
    check(TransitionTiming.end(estimated: 200, decoded: (150, false), fade: 5) == 200, "crossfade: the length of the server is good enough")
}
