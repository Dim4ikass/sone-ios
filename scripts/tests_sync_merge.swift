// Two devices with one profile: what arrives, who wins, and what goes away.
import Foundation

func testSyncMerge(_ folder: URL) async throws {
    let cloud = SyncCloud()
    cloud.pageSize = 4
    let one = SyncDevice("one", folder, cloud), two = SyncDevice("two", folder, cloud)
    try await one.add(0..<5)
    try await one.like(1)
    try await one.list(firstList, "List", songs: [2, 0, 1])
    try await one.rows("UPDATE playlists SET folder_id=NULL")
    try await one.rows("INSERT INTO play_history(track_id,started_at,listened_sec,source_playlist_id) SELECT id,1700000100,33.25,? FROM tracks WHERE external_id='v2'", [firstList])
    try await one.rows("""
    INSERT INTO tracks(source,file_path,title,artist,album,duration_sec,format,preview,added_at)
    VALUES('local','ios:Documents/a.flac','File','A','B',10,'flac',0,1700000000)
    """)
    try await two.add(4..<7)
    try await two.like(5)

    let start = try await one.sync()
    check(start.hasChanges && cloud.problems.isEmpty, "sync: the first upload \(cloud.problems)")
    check(cloud.item(.track, "youtube:v0")?.updatedAt == 1_700_000_000_000 && cloud.item(.playlist, firstList)?.updatedAt == SyncJournal.oldest,
          "sync: the first upload keeps the known times")
    check(cloud.item(.track, "local:" + SyncHash.hex("ios:Documents/a.flac")) != nil, "sync: a file is named by the hash of its path")
    let joined = try await two.sync()
    check(joined.outcome.changed.isSuperset(of: [.track, .playlist, .playlistTrack, .favorite, .history]), "sync: tells what has changed")
    check(try await two.songs(of: firstList) == ["v2", "v0", "v1"], "sync: a playlist arrives in its order")
    check(try await two.likes() == ["v1", "v5"], "sync: favorites of both devices")
    check(try await two.values("SELECT count(*) FROM tracks WHERE preview=0") == ["8"], "sync: songs of both devices, each once")
    check(try await two.values("SELECT listened_sec FROM play_history WHERE started_at=1700000100 AND source_playlist_id='\(firstList)'") == ["33.25"],
          "sync: the history arrives")
    try await one.sync()
    check(try await one.likes() == ["v1", "v5"], "sync: the first device gets the rest")

    let seen = cloud.pushes
    let quiet = try await (one.sync(), two.sync())
    check(!quiet.0.hasChanges && !quiet.1.hasChanges && cloud.pushes == seen && quiet.0.outcome.changed.isEmpty,
          "sync: without a change nothing is sent, and nothing is drawn again")

    try await two.rows("UPDATE settings SET value='4.0' WHERE key='crossfade_secs'")
    try await two.rows("INSERT OR REPLACE INTO settings(key,value) VALUES('crossfade_secs','4.0')")
    let sound = try await two.sync()
    check(sound.hasChanges, "sync: a setting is a change")
    try await one.sync()
    check(try await one.library.soundSettings().1.crossfade == 4, "sync: the setting arrives")
    // Reading them for the first time writes the target of the loudness.
    try await one.sync()
    try await two.library.saveSound(EqualizerSettings(), PlaybackEnhancements())
    try await two.sync()
    let changed = try await one.sync()
    check(changed.outcome.changed == [.setting] && !changed.hasChanges, "sync: the equalizer arrives and is not sent back \(changed.outcome.changed)")

    // Fields of a newer app survive a change by this one.
    var newer = cloud.item(.playlist, firstList)!
    if case .object(var fields) = newer.payload { fields["mood"] = .string("calm"); newer.payload = .object(fields) }
    newer.updatedAt = SyncJournal.now
    newer.origin = "pc"
    cloud.put(newer)
    cloud.put(SyncItem(type: "hologram", id: "x", payload: .object([:]), updatedAt: SyncJournal.now))
    try await one.sync()
    try await one.rows("UPDATE playlists SET title='Renamed'")
    try await one.sync()
    let renamed = cloud.item(.playlist, firstList)
    check(renamed?.payload?["mood"].string == "calm" && renamed?.payload?["title"].string == "Renamed" && renamed!.updatedAt > newer.updatedAt,
          "sync: unknown fields and kinds survive")

    cloud.wipe()
    try await one.sync()
    check(cloud.count(.track) == 8 && cloud.count(.favorite) == 2, "sync: a server that was set up anew is filled again \(cloud.count(.track))")
}

func testSyncDeletions(_ folder: URL) async throws {
    let cloud = SyncCloud()
    let one = SyncDevice("one", folder, cloud), two = SyncDevice("two", folder, cloud)
    try await one.add(0..<4)
    for n in 0..<3 { try await one.like(n) }
    try await one.list(firstList, "List", songs: [0, 1, 2, 3])
    try await one.sync()
    try await two.sync()

    try await two.rows("DELETE FROM favorites WHERE track_id=(SELECT id FROM tracks WHERE external_id='v1')")
    try await two.rows("DELETE FROM playlist_tracks WHERE track_id=(SELECT id FROM tracks WHERE external_id='v2')")
    try await two.sync()
    let gone = cloud.item(.favorite, "youtube:v1")
    check(gone?.deletedAt != nil && gone?.deletedAt == gone?.updatedAt && gone?.payload == nil, "sync: a removed heart leaves a tombstone")
    try await one.sync()
    check(try await one.likes() == ["v0", "v2"], "sync: the tombstone removes the heart elsewhere")
    check(try await one.songs(of: firstList) == ["v0", "v1", "v3"], "sync: the tombstone removes the song from the playlist")

    try await one.like(1, at: 1_700_000_009_000)
    try await one.sync()
    try await two.sync()
    check(try await two.likes() == ["v0", "v1", "v2"], "sync: a newer heart brings it back")

    // An old change does not undo a deletion, whoever sends it.
    try await one.rows("DELETE FROM playlists")
    try await one.sync()
    check(cloud.items.values.filter { $0.item.type == "playlist_track" }.allSatisfy { $0.item.deletedAt != nil } && cloud.count(.playlist) == 0,
          "sync: a playlist goes with all of its songs")
    var late = SyncItem(type: "playlist", id: firstList, payload: .object(["title": .string("Old")]), updatedAt: SyncJournal.oldest)
    late.origin = "pc"
    let old = late
    try await two.sync()
    try await two.library.sync("two") { try $0.receive([old]) }
    try await two.sync()
    check(try await two.values("SELECT count(*) FROM playlists") == ["0"], "sync: an old version does not undo a deletion")
    check(try await two.values("SELECT count(*) FROM tracks WHERE preview=0") == ["4"], "sync: the songs of a deleted playlist stay")

    // The history of a device that was emptied stays in the profile.
    try await one.rows("INSERT INTO play_history(track_id,started_at,listened_sec) SELECT id,1700000200,50 FROM tracks WHERE external_id='v0'")
    try await one.sync()
    try await one.rows("DELETE FROM play_history")
    try await one.sync()
    check(cloud.count(.history) == 1, "sync: the history only grows")

    // A favorite that arrives before its song waits for it.
    cloud.put(SyncItem(type: "favorite", id: "youtube:late", payload: .object(["added_at": .int(1_700_000_000_000)]), updatedAt: SyncJournal.now))
    try await one.sync()
    check(try await one.likes().contains("late") == false, "sync: a heart without its song is not shown")
    cloud.put(SyncItem(type: "track", id: "youtube:late", payload: .object([
        "source": .string("youtube"), "external_id": .string("late"), "source_url": .string("https://youtube.com/watch?v=late"),
        "title": .string("Late"), "artist": .string("A"), "album": .string(""), "duration_sec": .int(5), "format": .string(""),
        "generic_cover": .int(0), "added_at": .int(1_700_000_000_000)
    ]), updatedAt: SyncJournal.now))
    try await one.sync()
    check(try await one.likes().contains("late"), "sync: and appears together with it")

    // The other device has no such file, and its scan forgets it.
    try await one.rows("""
    INSERT INTO tracks(source,file_path,title,artist,album,duration_sec,format,preview,added_at)
    VALUES('local','ios:Documents/b.flac','File','A','B',10,'flac',0,1700000000)
    """)
    try await one.sync()
    try await two.sync()
    try await two.rows("DELETE FROM tracks WHERE source='local'")
    try await two.sync()
    let file = "local:" + SyncHash.hex("ios:Documents/b.flac")
    check(cloud.item(.track, file)?.payload?["file_path"].string == "ios:Documents/b.flac", "sync: a file of another device is not deleted from here")
    try await one.rows("INSERT INTO favorites(track_id,added_at) SELECT id,1700000000000 FROM tracks WHERE source='local'")
    try await one.sync()
    try await two.sync()
    let liked = try await two.values("SELECT t.title FROM favorites f JOIN tracks t ON t.id=f.track_id WHERE t.source='local'")
    check(liked == ["File"], "sync: a heart brings back a file that was forgotten here")
}

func testSyncConflicts(_ folder: URL) async throws {
    let cloud = SyncCloud()
    let one = SyncDevice("one", folder, cloud), two = SyncDevice("two", folder, cloud)
    try await one.add(0..<1)
    try await one.list(firstList, "Start", songs: [0])
    try await one.sync()
    try await two.sync()
    func title(_ device: SyncDevice) async throws -> String { try await device.values("SELECT title FROM playlists")[0] }

    // Both rename it. The first one did it later, but the second one sends first.
    let now = Date()
    try await one.rows("UPDATE playlists SET title='Newer'")
    try await two.rows("UPDATE playlists SET title='Older'")
    _ = try await one.cycle.capture(SyncLocal(changedAt: now))
    _ = try await two.cycle.capture(SyncLocal(changedAt: now.addingTimeInterval(-60)))
    try await two.sync()
    try await one.sync()
    try await two.sync()
    let titles = try await [title(one), title(two)]
    check(titles == ["Newer", "Newer"], "sync: the later change wins, whoever sends first")

    // The version of the server comes back as a conflict and replaces the one here.
    try await two.rows("UPDATE playlists SET title='Lost'")
    _ = try await two.cycle.capture(SyncLocal(changedAt: now))
    var winner = cloud.item(.playlist, firstList)!
    winner.payload = .object(["title": .string("Winner"), "legacy": .int(0), "exclude_from_mixes": .int(0)])
    winner.updatedAt = SyncJournal.now + 5_000
    winner.origin = "pc"
    let won = winner
    try await two.library.sync("two") { try $0.finish(accepted: [], rejected: [], conflicts: [won]) }
    check(try await two.library.sync("two") { try $0.outgoing(limit: 10) }.isEmpty, "sync: a conflict takes the lost version out of the queue")
    cloud.put(won)
    try await two.sync()
    check(try await title(two) == "Winner", "sync: the version of the conflict is shown")

    // Somebody changes an item while its last version is on the way.
    try await two.rows("UPDATE playlists SET title='A'")
    _ = try await two.cycle.capture(SyncLocal())
    let sent = try await two.library.sync("two") { try $0.outgoing(limit: 10) }
    try await two.rows("UPDATE playlists SET title='B'")
    _ = try await two.cycle.capture(SyncLocal())
    try await two.library.sync("two") { try $0.finish(accepted: sent, rejected: [], conflicts: []) }
    check(try await two.library.sync("two") { try $0.outgoing(limit: 10) }.first?.payload?["title"].string == "B",
          "sync: a change during the push is not lost")

    // Items that the server refuses do not come again and again.
    cloud.refuses = { $0.type == "playlist" }
    try await two.sync()
    let seen = cloud.pushes
    try await two.sync()
    check(cloud.pushes == seen, "sync: a refused item is not sent again and again")
    cloud.refuses = { _ in false }
    try await two.library.sync("two") { try $0.retryRejected() }
    try await two.sync()
    check(cloud.item(.playlist, firstList)?.payload?["title"].string == "B", "sync: after the next launch it gets another chance")

    cloud.status = 503
    try await two.rows("UPDATE playlists SET title='Offline'")
    do {
        try await two.sync()
        check(false, "sync: a failure is reported")
    } catch { check(error as? SyncFailure == .status(503), "sync: a failure is reported") }
    cloud.status = 200
    try await two.sync()
    check(cloud.item(.playlist, firstList)?.payload?["title"].string == "Offline", "sync: what was changed offline is sent later")
}

func testSyncPlaylists(_ folder: URL) async throws {
    let cloud = SyncCloud()
    let one = SyncDevice("one", folder, cloud), two = SyncDevice("two", folder, cloud)
    let url = "https://open.spotify.com/playlist/1"
    for device in [one, two] { try await device.add(0..<6) }
    try await one.list(secondList, "Same", url: url, songs: [0, 1, 2])
    try await two.list(firstList, "Same", url: url, songs: [2, 3])
    for _ in 0..<2 { for device in [one, two] { try await device.sync() } }
    let ids = try await (one.values("SELECT id FROM playlists"), two.values("SELECT id FROM playlists"))
    let songs = try await (one.songs(of: firstList), two.songs(of: firstList))
    check(ids.0 == [firstList] && ids.1 == [firstList], "sync: of two equal imports the smaller id stays")
    check(Set(songs.0) == ["v0", "v1", "v2", "v3"] && songs.0 == songs.1, "sync: with the songs of both, in the same order \(songs)")
    check(cloud.item(.playlist, secondList)?.deletedAt != nil && cloud.count(.playlistTrack) == 4, "sync: the other one leaves tombstones")
    let seen = cloud.pushes
    for device in [one, two] { try await device.sync() }
    check(cloud.pushes == seen, "sync: then both are at rest")

    // The same place on two devices.
    try await one.rows("INSERT INTO playlist_tracks SELECT '\(firstList)',id,100,1700000001000 FROM tracks WHERE external_id='v4'")
    try await two.rows("INSERT INTO playlist_tracks SELECT '\(firstList)',id,100,1700000002000 FROM tracks WHERE external_id='v5'")
    for _ in 0..<2 { for device in [one, two] { try await device.sync() } }
    let order = try await (one.songs(of: firstList), two.songs(of: firstList))
    check(order.0 == order.1 && order.0.suffix(2) == ["v4", "v5"], "sync: songs with the same place follow each other \(order)")
}

func testSyncStores(_ folder: URL) async throws {
    let remote = SyncValue(text: """
    {"track":"deezer:2","position_sec":12.7,"queue":{"list":[{"track":"deezer:1"},{"track":"deezer:2"},
      {"track":"deezer:2","playlist_id":"second"},{"track":"local:missing"}],
      "order":[1,3,2,0],"index":2,"shuffle":"normal","repeat":"one"}}
    """)!
    let resume = SyncResume(remote, updatedAt: 123, ids: ["deezer:1": "1", "deezer:2": "2"])
    let first = song(1, cover: nil), second = song(2, cover: nil)
    let restored = resume?.playbackQueue(from: [first, second])
    check(restored?.current?.playlistID == "second" && restored?.index == 1 && restored?.positions == [1, 2, 0]
        && restored?.repeatMode == .one && restored?.shuffle == .normal && resume?.position == 12.7,
          "sync: keep the current duplicate after dropping an unavailable song")
    check(resume?.playbackQueue(from: [first]) == nil, "sync: do not seek a neighbor if the offered track disappeared")
    let single = SyncResume(.object(["track": .string("deezer:2")]), updatedAt: 124, ids: ["deezer:2": "2"])
    check(single?.playbackQueue(from: [second])?.current?.id == "2", "sync: a track can resume without a queue")

    let cloud = SyncCloud()
    let one = SyncDevice("one", folder, cloud), two = SyncDevice("two", folder, cloud)
    let station = RadioStation(id: "s1", name: "Radio", stream: URL(string: "http://radio.example/live")!, logo: "https://radio.example/a.png",
                               country: "DE", codec: "MP3", bitrate: 128, tags: ["jazz", "soul"])
    check(RadioStation(station.syncValue(hasID: true)) == station, "sync: a station survives the way")
    check(RadioStation(.object(["name": .string("x"), "stream": .string("file:///a")])) == nil, "sync: a station must be on the internet")
    try await one.add(0..<3)
    one.stores[.radioStation] = [SyncLocal.Record(id: "s1", value: station.syncValue(hasID: false))]
    one.stores[.pinnedItem] = [
        SyncLocal.Record(id: "home/favorites", value: .object(["target": .string("favorites"), "position": .int(0)])),
        SyncLocal.Record(id: "home/playlist/\(firstList)", value: .object(["target": .string("playlist"), "playlist_id": .string(firstList), "position": .int(1)]))
    ]
    let queue = PlaybackMemory.Queue(list: [.init(id: "1"), .init(id: "2", playlistID: firstList), .init(id: "99"), .init(id: "3")],
                                     order: [3, 1, 2, 0], index: 1, shuffle: .off, repeatMode: .all)
    one.resume = SyncLocal.Resume(place: .init(trackID: "2", position: 42.04), queue: queue, savedAt: Date())
    try await one.sync()
    let arrived = try await two.sync().outcome
    check(arrived.stores[.radioStation]?.first?.value["stream"].string == station.stream.absoluteString
        && arrived.stores[.radioStation]?.first?.value["added_at"].int ?? 0 > 0, "sync: a radio station arrives with its time")
    check(arrived.stores[.pinnedItem]?.map(\.id) == ["home/favorites"], "sync: a pin waits for its playlist")
    check(arrived.resume?.position == 42 && arrived.resume?.memory.order.count == 3 && arrived.resume?.memory.index == 1
        && arrived.resume?.memory.repeatMode == .all && arrived.resume?.trackID != nil, "sync: playback can go on elsewhere")
    check(try await one.sync().outcome.resume == nil, "sync: but is not offered where it comes from")

    // An older place here does not replace the newer one of the profile.
    two.resume = SyncLocal.Resume(place: .init(trackID: "1", position: 5), queue: nil, savedAt: Date().addingTimeInterval(-3_600))
    check(try await two.sync().outcome.resume?.position == 42, "sync: an older place does not win")

    two.stores[.radioStation] = []
    try await two.sync()
    check(cloud.item(.radioStation, "s1")?.deletedAt != nil && cloud.item(.pinnedItem, "home/playlist/\(firstList)")?.deletedAt == nil,
          "sync: a station that was removed is gone, a hidden pin is not")

    let long = PlaybackMemory.Queue(list: (0..<5_000).map { .init(id: "\($0)", playlistID: firstList) }, order: Array(0..<5_000), index: 2_500)
    let names = Dictionary(uniqueKeysWithValues: (0..<5_000).map { ("\($0)", "spotify:\(String(repeating: "x", count: 100))\($0)") })
    let value = SyncLocal.Resume(place: .init(trackID: "2500", position: 1), queue: long, savedAt: Date()).syncValue(keys: names)
    let list = value?["queue"]["list"].list ?? []
    let index = value?["queue"]["index"].int ?? -1
    check((1...200).contains(list.count) && (value?.text.utf8.count ?? .max) <= 30_000 && list.indices.contains(index)
        && list[index]["track"].string == names["2500"], "sync: of a long queue \(list.count) songs around the current one")
}
