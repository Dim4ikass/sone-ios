// The sync against a server in memory that follows SYNC_PROTOCOL.md, with real databases in a temporary folder. Built and
// started together with tests.swift.
import Foundation
import FoundationNetworking

func testSync() async throws {
    testSyncLinks()
    testSyncHash()
    testSyncBatches()
    try await testSyncRefusals()
    try await testConnectController()
    try await testConnectRecovery()
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("sone-database-tests-\(UUID().uuidString)", isDirectory: true)
    defer {
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.removeItem(at: URL.applicationSupportDirectory)
    }
    try await testConnectTransfer(folder)
    try await testSyncMerge(folder)
    try await testSyncDeletions(folder)
    try await testSyncConflicts(folder)
    try await testSyncPlaylists(folder)
    try await testSyncStores(folder)
    try await testSyncPrivacy(folder)
    try await testAlbumBackup(folder)
    try await testSyncSpeed(folder)
    try await testSyncService(folder)
    try await testSyncPolling(folder)
    try await testThemeMigration(folder)
}

// MARK: - Links and parts

private func testSyncLinks() {
    let link = SyncServer(link: "sone://sync?url=https://Sync.Example.com/&token=\(syncKey)")
    check(link?.url.absoluteString == "https://sync.example.com" && link?.token == syncKey && link?.host == "sync.example.com",
          "sync link: address and token")
    check(SyncServer(link: "sone://sync?url=https%3A%2F%2Fa.example%2Fpath%2F&token=\(syncKey)")?.url.absoluteString == "https://a.example/path",
          "sync link: encoded address")
    let bad = [
        "sone://sync", "sone://sync?token=\(syncKey)", "sone://sync?url=https://a.example", "https://sync?url=https://a.example&token=\(syncKey)",
        "sone://other?url=https://a.example&token=\(syncKey)", "sone://sync?url=http://a.example&token=\(syncKey)",
        "sone://sync?url=https://&token=\(syncKey)", "sone://sync?url=https://user:pass@a.example&token=\(syncKey)",
        "sone://sync?url=https://a.example&token=\(syncKey)1", "sone://sync?url=https://a.example&token=sone_short",
        "sone://sync?url=file:///etc&token=\(syncKey)", "sone://sync?url=https://a.example&token=\(syncKey.replacingOccurrences(of: "-", with: "+"))"
    ]
    check(bad.allSatisfy { SyncServer(link: $0) == nil }, "sync link: refuses other schemes, no TLS and malformed tokens")
    check(SyncServer(input: " \(syncKey)\n", address: " ") == syncServer, "sync input: a token alone goes to the default server")
    check(SyncServer(input: syncKey, address: "https://b.example")?.host == "b.example", "sync input: a token with an address")
    check(SyncServer(input: "sone://sync?url=https://c.example&token=\(syncKey)", address: "https://b.example")?.host == "c.example",
          "sync input: a link brings its own address")
    check(SyncServer(input: "hello", address: "") == nil && SyncServer(input: syncKey, address: "b.example") == nil, "sync input: refuses the rest")
}

private func testSyncHash() {
    check(SyncHash.hex("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        && SyncHash.hex("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        && SyncHash.hex(String(repeating: "a", count: 1_000)) == "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3",
          "sync: SHA-256")
}

private func item(_ id: String, bytes: Int = 0, at time: Int64 = 1_700_000_000_000) -> SyncItem {
    SyncItem(type: "track", id: id, payload: .object(["title": .string(String(repeating: "ы", count: bytes / 2))]), updatedAt: time)
}

private func testSyncBatches() {
    let small = SyncBatch.split((0..<1_501).map { item("\($0)") })
    check(small.parts.map(\.count) == Array(repeating: 150, count: 10) + [1] && small.oversized.isEmpty, "sync parts: at most 150 items")
    check(small.parts.flatMap { $0.map(\.item.id) } == (0..<1_501).map(String.init), "sync parts: nothing is lost, the order stays")
    let large = SyncBatch.split((0..<100).map { item("\($0)", bytes: 30_000) })
    check(large.parts.count > 1 && large.parts.allSatisfy { $0.reduce(0) { $0 + $1.data.count + 1 } <= 750_000 }, "sync parts: at most 750 KB")
    let mixed = SyncBatch.split([item("a"), item("b", bytes: 33_000), item("c")])
    check(mixed.parts.map { $0.map(\.item.id) } == [["a", "c"]] && mixed.oversized.map(\.id) == ["b"], "sync parts: an item above 32 KB is left out")
    let frame = item("x").encodedSize
    check(SyncBatch.split([item("x", bytes: 32_768 - frame)]).oversized.isEmpty
        && SyncBatch.split([item("x", bytes: 32_770 - frame)]).oversized.count == 1, "sync parts: the limit counts bytes of the whole item")
    check(SyncBatch.split([]).parts.isEmpty, "sync parts: nothing to send")
}

private extension SyncItem {
    var encodedSize: Int { (try? SyncJSON.encoder.encode(self).count) ?? 0 }
}

private func testSyncRefusals() async throws {
    let cloud = SyncCloud()
    let client = SyncClient(server: syncServer, device: "one", send: cloud.answer)
    let items = (0..<10).map { item("\($0)") }
    cloud.refuses = { ["3", "7"].contains($0.id) }
    let receipt = try await client.push(SyncBatch.split(items).parts[0])
    check(receipt.rejected.map(\.id) == ["3", "7"] && receipt.accepted.count == 8 && cloud.items.count == 8 && cloud.pushes == 3,
          "sync 422: the refused items are left out, the rest goes again")
    cloud.refuses = { _ in false }
    cloud.maxItems = 3
    let divided = try await client.push(SyncBatch.split(items).parts[0])
    check(divided.accepted.count == 10 && divided.rejected.isEmpty, "sync 413: the part is divided")
    let invalid = Data(#"{"error":{"code":"invalid_request","message":""}}"#.utf8)
    check(SyncClient.failure(422, invalid) == .status(422) && SyncClient.failure(401, Data()) == .unauthorized
        && SyncClient.failure(413, Data()) == .tooLarge && SyncClient.failure(503, Data("<html>".utf8)) == .status(503),
          "sync: failures without an item")
    cloud.status = 401
    do {
        _ = try await client.profile()
        check(false, "sync 401: ends")
    } catch {
        check(error as? SyncFailure == .unauthorized, "sync 401: ends")
    }
    check([1, 2, 3, 4, 9].map(SyncService.pause) == [5, 30, 120, 600, 600], "sync: pauses after failures")
}

private func testConnectController() async throws {
    let remote = SyncClient(server: syncServer, device: "phone") { request in
        guard request.value(forHTTPHeaderField: "Authorization") == "Bearer \(syncKey)" else { return (Data(), 401) }
        switch request.url?.path {
        case "/v1/connect/devices":
            let row = #"{"device_id":"pc","device_name":"Test","platform":"windows","playing":true,"volume":0.4,"title":null}"#
            let own = row.replacingOccurrences(of: #""pc""#, with: #""phone""#)
            return (Data("{\"devices\":[\(row),\(row),\(own)]}".utf8), 200)
        case "/v1/connect/command":
            guard request.httpMethod == "POST", let data = request.httpBody,
                  let body = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  body["source_id"] as? String == "phone", body["target_id"] as? String == "pc",
                  let id = body["command_id"] as? String, UUID(uuidString: id) != nil,
                  let action = body["action"] as? String else { return (Data(), 400) }
            if action == "volume" {
                guard body["volume"] as? Double == 0.3 else { return (Data(), 400) }
            } else if body["volume"] != nil || !["play", "pause", "previous", "next"].contains(action) {
                return (Data(), 400)
            }
            return (Data(#"{"ok":true,"expires_at":15100}"#.utf8), 200)
        default: return (Data(), 404)
        }
    }
    let devices = try await remote.receivers()
    check(devices.map(\.id) == ["pc"] && devices.first?.volume == 0.4, "connect: unique remote receivers")
    for action in [SyncClient.Control.play, .pause, .previous, .next, .volume] {
        try await remote.control(.init(target: "pc", action: action, volume: action == .volume ? 0.3 : nil))
    }
    for value: Double? in [-0.1, 1.1, nil] {
        do {
            try await remote.control(.init(target: "pc", action: .volume, volume: value))
            check(false, "connect: volume rejected")
        } catch { check(error as? SyncFailure == .unexpected, "connect: reject malformed volume locally") }
    }
    let old = SyncClient(server: syncServer, device: "phone") { _ in (Data(), 404) }
    do {
        _ = try await old.receivers()
        check(false, "connect: unsupported")
    } catch { check(error as? SyncFailure == .status(404), "connect: unsupported server leaves sync available") }
}

private actor HandoffRelay {
    private(set) var writes = 0
    private(set) var reads = 0

    func answer(_ post: Bool, id: String) throws -> (Data, Int) {
        if post {
            writes += 1
            return (Data(#"{"ok":true}"#.utf8), 200)
        }
        reads += 1
        if reads == 1 { throw URLError(.networkConnectionLost) }
        if reads == 2 { return (Data(), 503) }
        let device = reads == 3 ? "other" : "pc"
        let playing = reads != 4
        let row = """
        {"devices":[{"device_id":"\(device)","device_name":"Test","platform":"windows","playing":\(playing),
         "volume":0.4,"accepted_handoff":"\(id)"}]}
        """
        return (Data(row.utf8), 200)
    }
}

@MainActor
private func testConnectRecovery() async throws {
    let order = SyncClient.Order(target: "pc", action: .handoff, trackID: "deezer:22", position: 450)
    let relay = HandoffRelay()
    let client = SyncClient(server: syncServer, device: "phone") { request in
        try await relay.answer(request.httpBody != nil, id: order.id.uuidString.lowercased())
    }
    try await client.control(order)
    try await ConnectTransfer.confirm(client, order) { true }
    let counts = await (relay.writes, relay.reads)
    check(counts == (1, 5), "connect: retry reads once per poll, ignore wrong receiver and state, never replay a command")
    let refused = SyncClient(server: syncServer, device: "phone") { _ in (Data(), 401) }
    do {
        try await ConnectTransfer.confirm(refused, order) { true }
        check(false, "connect: authorization failure must stop handoff")
    } catch SyncFailure.unauthorized {
        check(true, "connect: revoked session stops handoff")
    }
    for error: Error in [SyncFailure.unauthorized, SyncFailure.status(409), SyncFailure.status(429),
                         SyncFailure.unexpected, URLError(.cancelled), CancellationError()] {
        check(!SyncClient.canRetryRoster(error), "connect: refuse non-transient retries")
    }
    do {
        try await ConnectTransfer.confirm(client, order) { false }
        check(false, "connect: inactive session cannot accept acknowledgement")
    } catch ConnectTransfer.Failure.interrupted {
        check(await relay.reads == 5, "connect: no more reads after session ends")
    }
}

private func testConnectTransfer(_ folder: URL) async throws {
    let remote = SyncClient(server: syncServer, device: "phone") { request in
        if let data = request.httpBody, let fields = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let action = fields["action"] as? String
            if action == "handoff" {
                guard fields["track_id"] as? String == "deezer:22",
                      fields["position_ms"] as? Int == 450 else { return (Data(), 400) }
            } else {
                guard fields["revision"] as? String == "rev-2", fields["index"] as? Int == 2,
                      ["queue_move", "queue_remove", "queue_jump", "handoff_pause"].contains(action ?? ""),
                      action != "queue_move" || fields["to"] as? Int == 3 else { return (Data(), 400) }
            }
            return (Data(#"{"ok":true}"#.utf8), 200)
        }
        let row = """
        {"device_id":"pc","device_name":"Test","platform":"windows","playing":true,"volume":0.4,
         "last_seen_at":19000,"supports_handoff":true,"queue":{"revision":"rev-2","position_ms":450,"index":3,
         "items":[{"id":"deezer:22","title":"A"},{"id":"unavailable:1","title":"Local"},
                  {"id":"deezer:45","title":"Absent"},{"id":"deezer:22","title":"B"}]}}
        """
        let stale = row.replacingOccurrences(of: "19000", with: "2000").replacingOccurrences(of: #""pc""#, with: #""old""#)
        return (Data("{\"server_time\":20000,\"devices\":[\(row),\(stale)]}".utf8), 200)
    }
    let devices = try await remote.receivers(fresh: true)
    check(devices.map(\.id) == ["pc"], "connect: stale devices cannot trigger automatic handoff")
    guard let snapshot = devices.first?.queue else { check(false, "connect: queue snapshot"); return }
    let db = LibraryDatabase(folder: folder.appendingPathComponent("connect", isDirectory: true))
    _ = try await db.store([OnlineTrack(site: .deezer, id: "22", page: "https://example.org/song", title: "Known",
                                        artist: "Performer", album: "", duration: 78, cover: nil)])
    let queue = try await db.connectQueue(snapshot)
    check(queue?.index == 1 && queue?.list.count == 2 && queue?.current?.title == "Known",
          "connect: resolve known tracks with local metadata and preserve duplicate occurrence")
    let missing = SyncClient.RemoteQueue(revision: "r", items: snapshot.items, index: 2, position_ms: 0)
    let unmatched = try await db.connectQueue(missing)
    check(unmatched == nil, "connect: no substitute on missing current song")
    for action in [SyncClient.Control.move, .jump, .remove, .take] {
        try await remote.control(.init(target: "pc", action: action, revision: "rev-2", index: 2,
                                       to: action == .move ? 3 : nil))
    }
    try await remote.control(.init(target: "pc", action: .handoff, trackID: "deezer:22", position: 450))
    check(!SyncClient.Order(target: "pc", action: .move, revision: "r", index: 1, to: 1).valid &&
          !SyncClient.Order(target: "pc", action: .jump, revision: "r", index: 50).valid,
          "connect: refuse invalid queue positions")
    check(["file:///private", "local:secret", "deezer:https://bad", "spotify:", "youtube:../a"].allSatisfy {
        !ConnectTrack.valid($0)
    }, "connect: never transfer local paths or addresses")
}

// MARK: - Schedule

@MainActor
private func testSyncService(_ folder: URL) async throws {
    let cloud = SyncCloud()
    let suite = "sone.tests.sync.service"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    defer { defaults.removePersistentDomain(forName: suite) }
    let device = SyncDevice("x", folder, cloud)
    try await device.add(0..<3)
    var clock = Date()
    let sync = SyncService(defaults: defaults, library: device.library, send: cloud.answer, now: { clock }, pollPause: 25, changePause: 0.02)
    var changes: [Set<SyncEntity>] = []
    sync.read = { SyncLocal() }
    sync.onChange = { changes.append($0) }
    func rest() async {
        for _ in 0..<200 where sync.status != .syncing { try? await Task.sleep(for: .milliseconds(5)); if sync.status == .syncing { break } }
        for _ in 0..<1_000 where sync.status == .syncing { try? await Task.sleep(for: .milliseconds(5)) }
    }

    SyncKeychain.save(syncKey)
    await sync.wake()
    sync.changed()
    sync.setActive(true)
    check(cloud.pulls == 0 && SyncKeychain.token == nil, "sync service: without a profile nobody is asked, and an old token goes")
    cloud.status = 401
    check(await sync.connect(to: syncServer) == .syncTokenRefused && sync.account == nil && SyncKeychain.token == nil,
          "sync service: a wrong token does not connect")
    cloud.status = 200
    check(await sync.connect(to: syncServer) == nil && sync.account?.name == "P" && SyncKeychain.token == syncKey, "sync service: connects")
    await rest()
    check(cloud.count(.track) == 3 && sync.account?.lastSync != nil && sync.status == .idle, "sync service: the first round follows at once")

    // Shared 8 s cooldown for foreground return and key screen switches.
    var pulls = cloud.pulls
    sync.setActive(true)
    sync.pull()
    clock = clock.addingTimeInterval(7)
    sync.pull()
    await sync.finishChanges()
    check(cloud.pulls == pulls, "sync service: pull stays blocked within the 8 s cooldown")
    clock = clock.addingTimeInterval(1.5)
    sync.pull()
    await rest()
    check(cloud.pulls == pulls + 1, "sync service: pull runs once 8 s have elapsed")
    pulls = cloud.pulls
    sync.setActive(true)
    try? await Task.sleep(for: .milliseconds(30))
    check(cloud.pulls == pulls, "sync service: foreground return shares the 8 s cooldown")

    try await device.like(1)
    clock = clock.addingTimeInterval(1)
    sync.changed()
    await sync.finishChanges()
    check(cloud.count(.favorite) == 1, "sync service: a change is sent before the app sleeps")

    // playback_resume: 5 s minimum on pause/track change/background, 30 s during continuous playback.
    var position = 10.0
    sync.read = {
        position += 10
        return SyncLocal(resume: SyncLocal.Resume(place: .init(trackID: "1", position: position), queue: nil, savedAt: clock))
    }
    await sync.finishChanges()
    let firstResume = cloud.item(.playbackResume, "current")?.payload?["position_sec"].int
    clock = clock.addingTimeInterval(3)
    await sync.finishChanges()
    let blockedQuick = cloud.item(.playbackResume, "current")?.payload?["position_sec"].int
    clock = clock.addingTimeInterval(3)
    sync.changed(playback: true)
    try? await Task.sleep(for: .milliseconds(40))
    await rest()
    let afterPause = cloud.item(.playbackResume, "current")?.payload?["position_sec"].int
    check(firstResume == 20 && blockedQuick == 20 && afterPause == 40,
          "sync service: playback_resume uses 5 s spacing on pause/background (\(String(describing: firstResume)), \(String(describing: blockedQuick)), \(String(describing: afterPause)))")

    // During continuous playback (non-urgent change), 30 s spacing still applies.
    try await device.like(2)
    clock = clock.addingTimeInterval(10)
    sync.changed()
    try? await Task.sleep(for: .milliseconds(40))
    await rest()
    let duringPlayback = cloud.item(.playbackResume, "current")?.payload?["position_sec"].int
    clock = clock.addingTimeInterval(21)
    sync.changed()
    try? await Task.sleep(for: .milliseconds(40))
    await rest()
    let after30s = cloud.item(.playbackResume, "current")?.payload?["position_sec"].int
    check(cloud.count(.favorite) == 2 && duringPlayback == 40 && (after30s ?? 0) > 40,
          "sync service: continuous playback keeps 30 s resume spacing (\(String(describing: duringPlayback)) -> \(String(describing: after30s)))")
    sync.read = { SyncLocal() }

    let remoteTime = SyncJournal.now + 1_000
    let pc = SyncValue(text: """
    {"track":"youtube:v1","position_sec":42.0,"queue":{"list":[{"track":"youtube:v0"},
     {"track":"youtube:v1","playlist_id":"uuid"},{"track":"youtube:v2"}],"order":[2,1,0],
     "index":1,"shuffle":"smart","repeat":"all"}}
    """)!
    cloud.put(SyncItem(type: "playback_resume", id: "current", payload: pc, updatedAt: remoteTime, origin: "pc"))
    await sync.syncNow()
    await rest()
    var accepted: SyncResume?
    sync.onResume = { accepted = $0 }
    check(sync.resume?.track?.storedKey == "youtube:v1" && sync.resume?.position == 42 && sync.resume?.memory.shuffle == .smart,
          "sync: PC playback offers a resolved title before any view loads")
    check(MiniPlayer.canOffer(audio: .idle, radio: .idle) && MiniPlayer.canOffer(audio: .paused, radio: .paused)
        && !MiniPlayer.canOffer(audio: .playing, radio: .idle) && !MiniPlayer.canOffer(audio: .preparing, radio: .idle)
        && !MiniPlayer.canOffer(audio: .interrupted, radio: .idle) && !MiniPlayer.canOffer(audio: .idle, radio: .connecting)
        && !MiniPlayer.canOffer(audio: .idle, radio: .playing), "sync: only replace empty or paused controls")
    sync.dismissResume()
    await sync.syncNow()
    await rest()
    check(sync.resume == nil && accepted == nil, "sync: dismissing keeps the player silent across pulls")
    let android = SyncValue(text: """
    {"track":"youtube:v2","position_sec":17.4,"station":null,"queue":null}
    """)!
    cloud.put(SyncItem(type: "playback_resume", id: "current", payload: android, updatedAt: remoteTime + 1, origin: "android"))
    await sync.syncNow()
    await rest()
    check(sync.resume?.track?.title == "Song 2" && accepted == nil, "sync: Android playback is offered without autoplay")
    sync.takeResume()
    check(accepted?.track?.storedKey == "youtube:v2" && accepted?.position == 17.4 && sync.resume == nil,
          "sync: tapping the offer passes the Android track and timestamp to the player")

    cloud.status = 401
    await sync.syncNow()
    await rest()
    let pushes = cloud.pushes
    check(sync.status == .revoked && SyncAccount.load(from: defaults)?.isRevoked == true, "sync service: 401 ends the sync")
    cloud.status = 200
    try await device.add(3..<4)
    try await device.like(3)
    clock = clock.addingTimeInterval(1)
    sync.changed()
    sync.networkDidChange()
    await sync.finishChanges()
    check(cloud.pushes == pushes && sync.status == .revoked, "sync service: after that nobody asks by itself")
    await sync.syncNow()
    await rest()
    check(sync.status == .idle && cloud.count(.favorite) == 3, "sync service: until the user tries again")

    await sync.disconnect()
    let left = try await device.values("SELECT (SELECT count(*) FROM sync_items)+(SELECT count(*) FROM sync_state),count(*) FROM tracks")
    check(sync.account == nil && SyncKeychain.token == nil && left == ["0|4"] && SyncAccount.load(from: defaults) == nil && cloud.count(.track) == 4,
          "sync service: disconnecting forgets the profile, both libraries stay \(left)")
}

@MainActor
private func testSyncPolling(_ folder: URL) async throws {
    let pollSuite = "sone.tests.sync.poll"
    let pollDefaults = UserDefaults(suiteName: pollSuite)!
    pollDefaults.removePersistentDomain(forName: pollSuite)
    defer { pollDefaults.removePersistentDomain(forName: pollSuite) }
    let pollCloud = SyncCloud()
    let pollDevice = SyncDevice("poll", folder, pollCloud)
    let poller = SyncService(defaults: pollDefaults, library: pollDevice.library, send: pollCloud.answer, pollPause: 0.04, changePause: 0.02)
    poller.read = { SyncLocal() }
    check(await poller.connect(to: syncServer) == nil, "sync poll: connects")
    try? await Task.sleep(for: .milliseconds(140))
    let activePulls = pollCloud.pulls
    check(activePulls >= 2, "sync poll: polls periodically while active (\(activePulls))")
    poller.setActive(false)
    try? await Task.sleep(for: .milliseconds(60))
    let pausedPulls = pollCloud.pulls
    try? await Task.sleep(for: .milliseconds(140))
    check(pollCloud.pulls == pausedPulls, "sync poll: stops completely when inactive/background (\(pausedPulls) -> \(pollCloud.pulls))")
    try await pollDevice.add(0..<1)
    pollCloud.status = 503
    await poller.finishChanges()
    check(poller.status == .failed, "sync poll: background flush failed")
    pollCloud.status = 200
    poller.setActive(true)
    try? await Task.sleep(for: .milliseconds(140))
    check(poller.status == .idle && pollCloud.count(.track) == 1, "sync poll: foreground retries pending background changes")
    check(pollCloud.pulls > pausedPulls, "sync poll: resumes when active again (\(pausedPulls) -> \(pollCloud.pulls))")
    pollCloud.status = 401
    check(await poller.connect(to: syncServer) == .syncTokenRefused, "sync poll: replacement credentials refused")
    pollCloud.status = 200
    let beforeRetry = pollCloud.pulls
    try? await Task.sleep(for: .milliseconds(140))
    check(pollCloud.pulls > beforeRetry, "sync poll: original account keeps polling after failed replacement")
    await poller.disconnect()
}

// MARK: - Theme migration

@MainActor
private func testThemeMigration(_ folder: URL) async throws {
    check(AppDesignStyle(stored: "blockworld") == .blockworld && AppDesignStyle.blockworld.defaultWallpaper == .blockAuto,
          "Blockworld: restore style with automatic background")
    let worlds = Wallpaper.presets(for: .blockworld)
    check(worlds.count == 3 && worlds.allSatisfy { $0.suits(.blockworld) && !$0.suits(.scrapbook) }
          && Wallpaper.photo.suits(.blockworld), "Blockworld: isolated landscapes, custom photo supported")
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(secondsFromGMT: 0)!
    for (minute, expected) in [(359, Wallpaper.blockCave), (360, .blockValley), (1199, .blockValley), (1200, .blockCave)] {
        let date = Date(timeIntervalSince1970: Double(minute * 60))
        check(Wallpaper.blockAuto.resolvedBlock(at: date, calendar: utc) == expected, "Blockworld: clock boundary at minute \(minute)")
        check(worlds.dropFirst().allSatisfy { $0.resolvedBlock(at: date, calendar: utc) == $0 },
              "Blockworld: manual background stays fixed")
    }
    check(!AppDesignStyle.allCases.map(\.rawValue).contains("neumorphism"), "theme: no neumorphism in UI styles")
    check(AppDesignStyle(stored: "neumorphism") == .aura && AppDesignStyle(stored: " \"Neumorphism\" ") == .aura
        && AppDesignStyle(stored: "liquidGlass") == .liquidGlass && AppDesignStyle(stored: "unknown") == nil,
          "theme: legacy neumorphism maps to aura")

    let suite = "sone.tests.theme.migration"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(["unknown", "recent", "recent"], forKey: "home.order")
    var layout = HomeLayout.load(defaults)
    check(layout.order.first == .recent && layout.order.count == HomeLayout.Shelf.allCases.count,
          "home: restore order without duplicates and append new sections")
    layout.reorder(IndexSet(integer: 0), 2)
    layout[shows: .mixes] = false
    layout.save(defaults)
    check(HomeLayout.load(defaults) == layout && !layout.visible.contains(.mixes) && layout.order[1] == .recent,
          "home: persist reordering and visibility")
    layout.reorder(IndexSet(integer: 1), 0)
    check(layout.order.first == .recent, "home: move shelf back to top")
    layout.reorder(IndexSet([0, 1]), layout.order.count)
    check(layout.order.suffix(2).first == .recent && Set(layout.order).count == HomeLayout.Shelf.allCases.count,
          "home: move to end without losing a shelf")
    layout[shows: .mixes] = true
    check(layout.visible.contains(.mixes), "home: restore hidden section")
    defaults.set("neumorphism", forKey: "settings.design")
    let store = AppearanceStore(defaults: defaults)
    check(store.design == .silk && defaults.string(forKey: "settings.design") == "silk",
          "theme: stored neumorphism opens Silk on iOS")
    check(store.wallpaper == .loopAurora && defaults.string(forKey: "settings.wallpaper") == "loopAurora",
          "theme: first Silk preset is persisted")
    check(!store.wallpaperBlurred, "wallpaper: sharp by default")
    for previous in [false, true] {
        defaults.removeObject(forKey: "settings.wallpaperBlurred")
        defaults.set(previous, forKey: "settings.opaqueSurfaces")
        let updated = AppearanceStore(defaults: defaults)
        check(updated.wallpaperBlurred == previous && defaults.object(forKey: "settings.opaqueSurfaces") == nil,
              "wallpaper: migrate old surface setting \(previous) once")
    }
    store.wallpaperBlurred = true
    defaults.set(false, forKey: "settings.opaqueSurfaces")
    store.isAdaptive = true
    let restored = AppearanceStore(defaults: defaults)
    check(restored.isAdaptive && restored.wallpaperBlurred, "wallpaper blur and adaptive color choices override legacy values")
    store.wallpaperBlurred = false
    store.isAdaptive = false
    let reverted = AppearanceStore(defaults: defaults)
    check(!reverted.isAdaptive && !reverted.wallpaperBlurred, "both settings can be disabled")
    defaults.set("synthetic", forKey: "taste.local.1.sample")
    TasteFeedback.reset(in: defaults)
    check(defaults.object(forKey: "taste.local.1.sample") == nil && defaults.string(forKey: "settings.design") != nil,
          "reset forgets only taste hints in the selected defaults suite")
    let koi = DesignPreferences(wallpaper: .loopKoi, adaptive: true, blurred: false)
    koi.save(.silk, in: defaults)
    let neon = DesignPreferences(wallpaper: .neonRuby, adaptive: false, blurred: true)
    neon.save(.neon, in: defaults)
    for _ in 0..<4 {
        let saved = neon.resolve(.silk, in: defaults)
        check(saved.wallpaper == .loopKoi && saved.adaptive && !saved.blurred, "Silk keeps the koi pond on return")
        check(saved.resolve(.neon, in: defaults).wallpaper == .neonRuby, "Neon keeps its own palette")
    }
    DesignPreferences.removeAll(in: defaults)
    check(neon.resolve(.silk, in: defaults).wallpaper == AppDesignStyle.silk.defaultWallpaper, "Reset clears remembered presets")
    let choices = AppDesignStyle.allCases
    check(choices.count == 6 && Set(choices).count == 6 && !choices.contains(.swiss) && !choices.contains(.aura),
          "gallery: exactly six current designs")
    check(choices.first == .liquidGlass && choices.last == .neon && !choices.contains(.milk), "gallery: merged look")
    check(GalleryBounds.destination(0, step: -1) == 0 && GalleryBounds.destination(6, step: 1) == 6, "gallery: hard stops")
    check(GalleryBounds.destination(5, step: 1) == 6 && GalleryBounds.choices[6] == nil, "gallery: studio follows six classic designs")
    check(GalleryBounds.choices.compactMap { $0 } == AppDesignStyle.allCases, "gallery: original order retained")
    check(GalleryBounds.destination(3, step: -1) == 2 && GalleryBounds.destination(3, step: 1) == 4, "gallery: neighbors")
    check(GalleryBounds.drag(80, stride: 100, index: 0) == 8 && GalleryBounds.drag(-80, stride: 100, index: 6) == -8, "gallery: edge resistance")
    defaults.set("milk", forKey: "settings.design")
    defaults.set("milkPetal", forKey: "settings.wallpaper")
    let hybrid = AppearanceStore(defaults: defaults)
    check(hybrid.design == .neon && hybrid.wallpaper == .loopSakura, "theme: Milk opens Neon Glass")
    for design in choices {
        defaults.set(design.rawValue, forKey: "settings.design")
        defaults.set("retired-preset", forKey: "settings.wallpaper")
        let migrated = AppearanceStore(defaults: defaults)
        check(migrated.wallpaper == design.defaultWallpaper &&
              defaults.string(forKey: "settings.wallpaper") == design.defaultWallpaper.rawValue,
              "theme: removed wallpaper is repaired on disk for \(design)")
        defaults.set("photo", forKey: "settings.wallpaper")
        let own = AppearanceStore(defaults: defaults)
        check(own.wallpaper == .photo, "theme: own photo survives migration for \(design)")
    }
    for choice in choices {
        check(AppDesignStyle(stored: choice.rawValue) == choice && choice.defaultWallpaper.design == choice
              && Wallpaper.presets(for: choice).contains(choice.defaultWallpaper) && Wallpaper.photo.suits(choice),
              "gallery: default wallpaper and custom photo for \(choice)")
    }
    defaults.set("swiss", forKey: "settings.design")
    defaults.set("photo", forKey: "settings.wallpaper")
    let migrated = AppearanceStore(defaults: defaults)
    check(migrated.design == .neon && migrated.wallpaper == .photo, "theme: Swiss to Neon keeps photo")
    for precise in [false, true] {
        let groups = EqualizerCurve.groups(precise: precise)
        check(groups.count == (precise ? 10 : 7) && groups.flatMap { Array($0) } == Array(0..<10),
              "EQ: every band covered once")
    }
    check(EqualizerCurve.underwater.isValidProfile && EqualizerCurve.underwater.bands.last == -12,
          "EQ: underwater profile attenuates high frequencies")
    check(!EqualizerCurve(preamp: 0, bands: [1]).isValidProfile, "EQ: reject truncated profiles")
    check(!EqualizerCurve(preamp: 8, bands: EqualizerCurve.flat.bands).isValidProfile, "EQ: reject unsafe gain")
    var curve = EqualizerCurve.flat
    curve.bands[1] = 4
    curve.setGain(6, in: 0..<2)
    check(curve.bands == [4,8,0,0,0,0,0,0,0,0], "EQ: retain pair offset")
    curve.setGain(11, in: 0..<2)
    check(curve.bands[1] == 12 && curve.gain(in: 0..<2) == 11, "EQ: clip at ceiling")
    curve.setGain(-20, in: 0..<2)
    check(curve.gain(in: 0..<2) == -12, "EQ: clip at floor")

    // Cloud setting with neumorphism maps safely to aura in SQLite.
    let cloud = SyncCloud()
    cloud.put(SyncItem(type: "setting", id: "design", payload: .object(["value": .string("neumorphism")]), updatedAt: SyncJournal.now))
    let device = SyncDevice("theme", folder, cloud)
    _ = try await device.sync()
    let synced = try await device.library.storedDesign()
    let rawSynced = try await device.values("SELECT value FROM settings WHERE key='design'")
    check(synced == .aura && rawSynced == ["aura"], "theme: cloud setting neumorphism maps to aura (\(rawSynced))")

    // Legacy .sonebackup with neumorphism maps safely to aura on import.
    let backupURL = folder.appendingPathComponent("legacy.sonebackup")
    do {
        let backup = try SQLite(backupURL.path)
        try backup.migrate()
        try backup.rows("INSERT OR REPLACE INTO settings(key,value) VALUES('design','neumorphism')")
        try backup.rows("INSERT INTO settings(key,value) VALUES(?,?)", [
            "liked_album:deezer:42", #"{"title":"Test","artist":"Nord","deezerId":42,"type":"album"}"#
        ])
        try backup.rows("INSERT INTO settings(key,value) VALUES('liked_album:deezer:99','{}')")
        try backup.script("PRAGMA wal_checkpoint(TRUNCATE); PRAGMA journal_mode=DELETE")
    }
    let target = LibraryDatabase(folder: folder.appendingPathComponent("backup-target", isDirectory: true))
    _ = try await target.merge(backupURL)
    let imported = try await target.storedDesign()
    check(imported == .aura, "theme: backup setting neumorphism maps to aura")
    let release = DeezerRelease(id: 42, title: "Test", cover: nil, date: nil, type: "album")
    let remote = LibraryAlbum(release: release, artist: "Nord")
    let likes = try await target.likedAlbums()
    check(likes == [remote.id: remote], "library: a remote album survives backup import, malformed data is ignored")
    try await target.setLike(remote, liked: false)
    let local = LibraryAlbum(id: "test\nnord", title: "Test", artist: "Nord", trackIDs: ["1", "2"])
    try await target.setLike(local, liked: true)
    let snapshot = try await target.snapshot()
    check(snapshot.likedAlbums.count == 1 && snapshot.likedAlbums[local.id]?.trackIDs == [] && snapshot.favorites.isEmpty,
          "library: album likes are independent of track IDs and favorites")
    try await target.setLike(local, liked: false)
    let empty = try await target.likedAlbums()
    check(empty.isEmpty, "library: removing an album heart survives a database reload")
}

private func testAlbumBackup(_ folder: URL) async throws {
    let source = SyncDevice("album-source", folder, SyncCloud())
    let prefix = "https://e-cdns-images.dzcdn.net/images/cover/0123456789abcdef0123456789abcdef/"
    let original = prefix + "500x500-000000-80-0-0.jpg?discard-this#fragment"
    let canonical = prefix + "250x250-000000-80-0-0.jpg"
    let other = original.replacingOccurrences(of: "e-cdns-images", with: "cdn-images")
    let covers = [original, other, "https://images.example/discard-this", "file:///discard-this",
                  original.replacingOccurrences(of: ".net/", with: ".net.example/"),
                  original.replacingOccurrences(of: "cover/", with: "artist/")]
    for (index, address) in covers.enumerated() {
        let id = index + 1
        let json = #"{"title":"Test","artist":"Nord","deezerId":\#(id),"coverUrl":"\#(address)"}"#
        try await source.rows("INSERT INTO settings(key,value) VALUES(?,?)", ["liked_album:deezer:\(id)", json])
    }
    try await source.rows("INSERT INTO settings(key,value) VALUES(?,?)", [
        "liked_album:local:test\nnord", #"{"title":"Test","artist":"Nord","coverUrl":"file:///discard-this"}"#
    ])
    try await source.rows("INSERT INTO settings(key,value) VALUES('liked_album:deezer:9','discard-this')")
    try await source.rows("""
    INSERT INTO tracks(source,file_path,title,artist,album,duration_sec,format,added_at)
    VALUES('local','ios:Documents/sample.m4a','Song','Nord','Test',42,'m4a',1)
    """)
    let before = try await source.values("SELECT * FROM tracks")
    let originals = try await source.values("SELECT key,value FROM settings WHERE key GLOB 'liked_album:*' ORDER BY key")
    let visible = try await source.library.likedAlbums()
    check(visible["deezer:1"]?.release?.cover == canonical &&
          visible["deezer:2"]?.release?.cover == canonical.replacingOccurrences(of: "e-cdns-images", with: "cdn-images") &&
          visible.values.compactMap { $0.release?.cover }.count == 2, "album likes: restrict covers to public Deezer paths")
    let file = try await BackupExporter.create(from: source.library)
    defer { BackupExporter.clear() }
    let bytes = try Data(contentsOf: file)
    check(bytes.range(of: Data("discard-this".utf8)) == nil && bytes.range(of: Data("fragment".utf8)) == nil,
          "album likes: no private URL, query, fragment or malformed record in the exported file")
    let after = try await source.values("SELECT * FROM tracks")
    let stored = try await source.values("SELECT key,value FROM settings WHERE key GLOB 'liked_album:*' ORDER BY key")
    check(before == after && originals == stored, "album likes: export leaves source tracks and metadata unchanged")
    // A copy produced elsewhere may still carry an arbitrary URL or a malformed row.
    do {
        let copy = try SQLite(file.path)
        try copy.rows("UPDATE settings SET value=? WHERE key='liked_album:deezer:3'", [
            #"{"title":"Test","artist":"Nord","deezerId":3,"coverUrl":"https://images.example/discard-this"}"#
        ])
        try copy.rows("INSERT INTO settings(key,value) VALUES('liked_album:deezer:9','discard-this')")
    }
    let target = SyncDevice("album-restored", folder, SyncCloud())
    _ = try await target.library.merge(file)
    let transferred = try await target.values("SELECT value FROM settings WHERE key GLOB 'liked_album:*'")
    check(!transferred.contains { $0.contains("discard-this") }, "album likes: unsafe values never enter the target database")
    let restored = try await target.library.likedAlbums()
    check(restored == visible && restored.count == covers.count + 1, "album likes: local and online hearts survive export and import")
}

// MARK: - Token and speed

private func testSyncPrivacy(_ folder: URL) async throws {
    let cloud = SyncCloud()
    let one = SyncDevice("one", folder, cloud)
    try await one.add(0..<3)
    try await one.sync()
    let defaults = UserDefaults(suiteName: "sone.tests.sync")!
    defer { defaults.removePersistentDomain(forName: "sone.tests.sync") }
    SyncKeychain.save(syncKey)
    defer { SyncKeychain.save(nil) }
    SyncAccount.save(SyncAccount(url: syncServer.url, profileID: "p", name: "P"), to: defaults)
    check(SyncAccount.load(from: defaults)?.name == "P" && SyncAccount.device(in: defaults) == SyncAccount.device(in: defaults), "sync: the account is kept")
    check(!defaults.dictionaryRepresentation().values.contains { "\($0)".contains(syncKey) || ($0 as? Data)?.range(of: Data(syncKey.utf8)) != nil },
          "sync: the token is not in the settings")

    let file = try await BackupExporter.create(from: one.library)
    defer { BackupExporter.clear() }
    let bytes = try Data(contentsOf: file)
    check(bytes.count > 10_000 && bytes.range(of: Data("sone_".utf8)) == nil && bytes.range(of: Data("sync_".utf8)) == nil,
          "sync: neither the token nor the journal is in a backup")
    let copy = try SQLite(file.path, readOnly: true)
    check(try copy.version() == 7 && copy.rows("SELECT count(*) AS n FROM tracks").first?["n"] == "3", "sync: the backup stays as it was")

    let log = DiagnosticLog(file: folder.appendingPathComponent("log.json"))
    for text in ["Bearer \(syncKey)", "sone://sync?url=https://a.example&token=\(syncKey)", syncKey, "refused token \(syncKey)."] { log.add(.error, .sync, text) }
    log.flush()
    let saved = try String(contentsOf: folder.appendingPathComponent("log.json"), encoding: .utf8)
    check(!log.report().contains(syncKey) && !saved.contains(syncKey) && !log.report().contains("aB3_"), "sync: no token in the log")
    cloud.refuses = { _ in true }
    try await one.rows("UPDATE tracks SET title='Secret title'")
    try await one.sync()
    check(!DiagnosticLog.shared.report().contains(syncKey) && !DiagnosticLog.shared.report().contains("Secret"), "sync: neither token nor titles after refusals")
}

private func testSyncSpeed(_ folder: URL) async throws {
    let cloud = SyncCloud()
    let one = SyncDevice("one", folder, cloud), two = SyncDevice("two", folder, cloud)
    try await one.rows("""
    WITH RECURSIVE n(i) AS (SELECT 0 UNION ALL SELECT i+1 FROM n WHERE i<1599)
    INSERT INTO tracks(source,external_id,source_url,title,artist,album,duration_sec,format,preview,added_at)
    SELECT 'youtube','v'||i,'https://youtube.com/watch?v=v'||i,'Song '||i,'Artist','Album',200,'opus',0,1700000000 FROM n
    """)
    try await one.rows("INSERT INTO favorites(track_id,added_at) SELECT id,1700000000000 FROM tracks")
    try await one.rows("INSERT INTO playlists(id,title) VALUES(?,'All')", [firstList])
    try await one.rows("INSERT INTO playlist_tracks SELECT ?,id,id,1700000000000 FROM tracks", [firstList])
    try await one.rows("INSERT INTO play_history(track_id,started_at,listened_sec) SELECT id,1700000000+id,100 FROM tracks")
    func time(_ work: () async throws -> Void) async throws -> Double {
        let start = Date()
        try await work()
        return Date().timeIntervalSince(start)
    }
    let upload = try await time { try await one.sync() }
    let download = try await time { try await two.sync() }
    let quiet = try await time { _ = try await one.cycle.capture(SyncLocal()) }
    check(cloud.count(.track) == 1_600 && cloud.count(.playlistTrack) == 1_600 && cloud.problems.isEmpty, "sync: 1600 songs go up")
    let count = try await two.songs(of: firstList).count
    check(count == 1_600, "sync: and come down")
    check(upload < 20 && download < 20 && quiet < 1, String(format: "sync: up %.2f s, down %.2f s, nothing new %.3f s", upload, download, quiet))
}
