// Database and logic tests for disliked_recommendations, track/artist radio, and playlist suggestions.
// Built and started together with tests.swift on real temporary SQLite databases.
import Foundation

func testRecommendations() async throws {
    var pull = HomePull()
    pull.update(12)
    check(!pull.finish(), "home: ignore overscroll without a user gesture")
    pull.begin()
    for step in [4, 12, 11, 12, 10] { pull.update(step) }
    check(pull.ticks == 1 && !pull.finish(), "home: one haptic, release below threshold cancels")
    pull.begin()
    pull.update(14)
    let accepted = pull.finish()
    check(accepted && !pull.finish() && pull.stage == 0 && pull.ticks == 2,
          "home: one refresh per completed pull")
    let response = try JSON(Data("""
    {"query":{"pages":[{"title":"Billie Eilish","extract":"American singer and songwriter",
    "langlinks":[{"lang":"de","title":"Billie Eilish"},{"lang":"ru","title":"Айлиш, Билли"}]}]}}
    """.utf8))
    let introduction = Wikipedia.parseIntroduction(response, language: "en", target: "ru")
    check(introduction?.link == "Айлиш, Билли", "artist biography: localized title by Wikipedia language link")
    check(introduction?.biography.page?.host == "en.wikipedia.org", "artist biography: retain original source")
    let unrelated = try JSON(Data(#"{"query":{"pages":[{"title":"Example","extract":"A village."}]}}"#.utf8))
    check(Wikipedia.parseIntroduction(unrelated, language: "en", target: "de") == nil,
          "artist biography: ignore unrelated exact title")
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("sone-database-tests-recommendations-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: folder) }

    testOfflineQuota()
    testOfflineQuotaFull()
    try await testHomeResume(folder)
    try await testReviewedDuplicates(folder)
    try await testDislikesDatabase(folder)
    try await testRadioDatabase(folder)
    try await testPlaylistSuggestionsDatabase(folder)
}

private func makeLibrary(_ folder: URL) -> LibraryDatabase {
    LibraryDatabase(folder: folder.appendingPathComponent(UUID().uuidString, isDirectory: true))
}

private func seedOnlineTrack(
    _ db: LibraryDatabase,
    externalID: String,
    title: String,
    artist: String,
    preview: Bool = false
) async throws -> String {
    let rows = try await db.sync("test") { journal in
        try journal.db.rows("""
        INSERT INTO tracks(source,external_id,source_url,title,artist,album,duration_sec,format,preview)
        VALUES('deezer',?,'https://www.deezer.com/track/'||?,?,?,'Album',200,'',?)
        RETURNING id
        """, [externalID, externalID, title, artist, preview ? "1" : "0"])
    }
    return rows.first?["id"] ?? ""
}

private func deezerSong(_ id: Int64, title: String, artist: String) -> DeezerSong {
    DeezerSong(id: id, artist: artist, title: title, album: "Album", cover: nil, duration: 200, date: nil)
}

// MARK: - disliked_recommendations

private func testDislikesDatabase(_ folder: URL) async throws {
    let db = makeLibrary(folder)
    let t1 = try await seedOnlineTrack(db, externalID: "d1", title: "Track One", artist: "Alpha, Guest")
    let t2 = try await seedOnlineTrack(db, externalID: "d2", title: "Track Two", artist: "Alpha")
    let t3 = try await seedOnlineTrack(db, externalID: "d3", title: "Track Three", artist: "Guest")
    let t4 = try await seedOnlineTrack(db, externalID: "d4", title: "Track Four", artist: "Beta")

    let first = try await db.dislike(t1, blockArtist: false)
    check(first.count == 1 && !first[0].isArtist && first[0].title == "Track One",
          "dislikes: inserts track entry and returns it for undo")

    let duplicate = try await db.dislike(t1, blockArtist: false)
    let afterDup = try await db.dislikes()
    check(duplicate.isEmpty && afterDup.count == 1,
          "dislikes: no duplicates on repeated dislike")

    let hiddenTrackOnly = try await db.hiddenMusic()
    check(hiddenTrackOnly.covers(artist: "Alpha, Guest", title: "Track One")
        && !hiddenTrackOnly.covers(artist: "Alpha", title: "Track Two")
        && !hiddenTrackOnly.covers(artist: "Beta", title: "Track Four"),
          "dislikes: track entry filters only that track")

    let withArtist = try await db.dislike(t1, blockArtist: true)
    let afterArtist = try await db.dislikes()
    check(withArtist.count == 1 && withArtist[0].isArtist && afterArtist.count == 2,
          "dislikes: blocking artist adds only missing artist entry without duplicating track")

    let hiddenArtist = try await db.hiddenMusic()
    check(hiddenArtist.covers(artist: "Alpha", title: "Track Two")
        && hiddenArtist.covers(artist: "Someone, Alpha", title: "Collab")
        && !hiddenArtist.covers(artist: "Guest", title: "Track Three")
        && !hiddenArtist.covers(artist: "Beta", title: "Track Four"),
          "dislikes: artist entry hides primary artist tracks and leaves guests and others allowed")

    try await db.removeDislikes(withArtist)
    let afterUndoArtist = try await db.dislikes()
    let hiddenAfterUndoArtist = try await db.hiddenMusic()
    check(afterUndoArtist.count == 1 && !afterUndoArtist[0].isArtist
        && !hiddenAfterUndoArtist.covers(artist: "Alpha", title: "Track Two")
        && hiddenAfterUndoArtist.covers(artist: "Alpha, Guest", title: "Track One"),
          "dislikes: undo removes only the entries inserted by that action")

    try await db.removeDislike(first[0])
    let afterRestoreAll = try await db.dislikes()
    let hiddenEmpty = try await db.hiddenMusic()
    check(afterRestoreAll.isEmpty && !hiddenEmpty.covers(artist: "Alpha, Guest", title: "Track One"),
          "dislikes: restore removes entry and stops filtering")

    // Verify disliked_recommendations does not enter sync v7.
    _ = try await db.dislike(t2, blockArtist: false)
    _ = try await db.dislike(t3, blockArtist: false)
    _ = try await db.dislike(t4, blockArtist: false)
    let syncTypes = try await db.sync("dev") { journal -> [String] in
        _ = try journal.capture(SyncLocal())
        return try journal.db.rows("SELECT DISTINCT type FROM sync_items").compactMap { $0["type"] }
    }
    check(!syncTypes.contains("dislike") && !syncTypes.contains("disliked_recommendations"),
          "dislikes: excluded from sync v7")
}

// MARK: - Radio filtering, exclude_ids, and offline fallback

private func testRadioDatabase(_ folder: URL) async throws {
    let db = makeLibrary(folder)
    let seed = try await seedOnlineTrack(db, externalID: "r1", title: "Seed Song", artist: "Seed Artist")
    let ownLib = try await seedOnlineTrack(db, externalID: "r2", title: "Own Followup", artist: "Seed Artist")
    let otherLib = try await seedOnlineTrack(db, externalID: "r3", title: "Other Lib", artist: "Other Artist")
    let excludedLib = try await seedOnlineTrack(db, externalID: "r4", title: "Excluded Lib", artist: "Seed Artist")
    let dislikedLib = try await seedOnlineTrack(db, externalID: "r5", title: "Disliked Lib", artist: "Seed Artist")
    let previewOnly = try await seedOnlineTrack(db, externalID: "r6", title: "Preview Only", artist: "Seed Artist", preview: true)
    _ = try await db.dislike(dislikedLib, blockArtist: false)

    let profile = try await db.mixProfile(cached: [])
    let candidates = [
        deezerSong(101, title: "Seed Song", artist: "Seed Artist"),
        deezerSong(102, title: "Disliked Lib", artist: "Seed Artist"),
        deezerSong(103, title: "Fresh Pick A", artist: "Similar A"),
        deezerSong(104, title: "Fresh Pick A", artist: "Similar A"),
        deezerSong(105, title: "Fresh Pick B", artist: "Similar B")
    ]
    let online = try await db.finishRadio(
        candidates: candidates,
        profile: profile,
        seedArtist: "Seed Artist",
        blockedIDs: [seed, excludedLib],
        limit: 2
    )
    check(online.map(\.title) == ["Fresh Pick A", "Fresh Pick B"],
          "radio: filters seed, disliked, excluded and duplicate candidates")

    let offline = try await db.finishRadio(
        candidates: [],
        profile: profile,
        seedArtist: "Seed Artist",
        blockedIDs: [seed, excludedLib],
        limit: 10
    )
    let offlineIDs = offline.map(\.id)
    check(offlineIDs.first == ownLib
        && offlineIDs.contains(otherLib)
        && !offlineIDs.contains(seed)
        && !offlineIDs.contains(excludedLib)
        && !offlineIDs.contains(dislikedLib)
        && !offlineIDs.contains(previewOnly),
          "radio offline fallback: prioritizes seed artist and excludes blocked, disliked and preview tracks")
}

// MARK: - Playlist suggestions, exclude_ids, and offline fallback

private func testPlaylistSuggestionsDatabase(_ folder: URL) async throws {
    let db = makeLibrary(folder)
    let inList1 = try await seedOnlineTrack(db, externalID: "p1", title: "List Song 1", artist: "Core Artist")
    let inList2 = try await seedOnlineTrack(db, externalID: "p2", title: "List Song 2", artist: "Core Artist")
    let sameArtistFresh = try await seedOnlineTrack(db, externalID: "p3", title: "Core Deep Cut", artist: "Core Artist")
    let sameArtistExcluded = try await seedOnlineTrack(db, externalID: "p4", title: "Core Shown Before", artist: "Core Artist")
    let otherFresh = try await seedOnlineTrack(db, externalID: "p5", title: "Other Fresh", artist: "Side Artist")
    let dislikedTrack = try await seedOnlineTrack(db, externalID: "p6", title: "Hidden Song", artist: "Core Artist")
    _ = try await db.dislike(dislikedTrack, blockArtist: false)

    let playlistID = try await db.createPlaylist("Focus")
    try await db.add([inList1, inList2], toPlaylist: playlistID)

    let taste = try await db.playlistTaste(for: playlistID)
    check(taste.profile.artists.first == "core artist"
        && taste.memberIDs == [inList1, inList2]
        && !taste.profile.allows(artist: "Core Artist", title: "List Song 1")
        && !taste.profile.allows(artist: "Core Artist", title: "Hidden Song"),
          "playlist suggestions: taste derives playlist artists and blocks members and dislikes")

    let a = deezerSong(205, title: "Known", artist: "Core Artist")
    let b = deezerSong(206, title: "Unheard", artist: "Core Artist")
    var discovery = MixProfile()
    discovery.heard.insert(MixText.key(a.artist, a.title))
    check(MixPicks(releases: [a, b]).select(.releases, for: discovery) == [b], "New Finds skips heard songs")
    var charts = ChartArchive()
    charts.record([b, a], day: 1)
    charts.record([a], day: 8)
    charts.record([b, b, a], day: 8)
    check(charts.ranking(.week, day: 8).songs == [b, a] && charts.ranking(.week, day: 8).count == 1,
          "chart: one vote per song and day, weekly boundary")
    charts.record([a], day: 9)
    check(charts.ranking(.month, day: 9).songs == [a, b] && charts.ranking(.month, day: 9).count == 3,
          "chart: rank by points across observed days")
    charts.record([b], day: 374)
    check(charts.ranking(.year, day: 374).songs == [b], "chart: drop expired entries")
    let mixes = [Mix(kind: .daily, tracks: []), Mix(kind: .pop, tracks: []), Mix(kind: .rock, tracks: [])]
    check(MixKind.pop.number(in: mixes) == 1 && MixKind.rock.number(in: mixes) == 2
          && MixKind.daily.number(in: mixes) == nil, "mix: numbered by personal order")
    // Online picks: playlist members and dislikes filtered out; exclude_ids deferred behind fresh picks.
    let picks = MixPicks(
        familiar: [
            deezerSong(201, title: "List Song 1", artist: "Core Artist"),
            deezerSong(202, title: "Hidden Song", artist: "Core Artist"),
            deezerSong(203, title: "Core Shown Before", artist: "Core Artist"),
            deezerSong(204, title: "Online Fresh 1", artist: "Core Artist"),
            deezerSong(205, title: "Online Fresh 2", artist: "Core Artist")
        ],
        related: [
            deezerSong(206, title: "Online Related 1", artist: "Related Artist"),
            deezerSong(207, title: "Online Related 2", artist: "Related Artist")
        ]
    )
    let online = try await db.finishPlaylistSuggestions(
        for: playlistID,
        picks: picks,
        exclude: [sameArtistExcluded],
        limit: 4
    )
    let onlineTitles = Set(online.map(\.title))
    check(online.count == 4
        && !onlineTitles.contains("List Song 1")
        && !onlineTitles.contains("Hidden Song")
        && !onlineTitles.contains("Core Shown Before")
        && onlineTitles.isSuperset(of: ["Online Fresh 1", "Online Fresh 2", "Online Related 1", "Online Related 2"]),
          "playlist suggestions online: excludes playlist items, dislikes and previously shown exclude_ids")

    // Offline fallback: fresh matching artist first, then fresh other, then excluded matching, never members/dislikes.
    let offline = try await db.finishPlaylistSuggestions(
        for: playlistID,
        picks: nil,
        exclude: [sameArtistExcluded],
        limit: 8
    )
    let offlineIDs = offline.map(\.id)
    check(offlineIDs == [sameArtistFresh, otherFresh, sameArtistExcluded],
          "playlist suggestions offline fallback: orders fresh match, fresh other, then excluded and skips members/dislikes")
}

private func testReviewedDuplicates(_ folder: URL) async throws {
    let db = makeLibrary(folder)
    let id = try await db.createPlaylist("Review")
    let a = try await seedOnlineTrack(db, externalID: "r1", title: "Test", artist: "Alpha")
    let b = try await seedOnlineTrack(db, externalID: "r2", title: "Test", artist: "Alpha")
    let c = try await seedOnlineTrack(db, externalID: "r3", title: "Test", artist: "Beta")
    let d = try await seedOnlineTrack(db, externalID: "r4", title: "Test", artist: "Alpha")
    try await db.add([a,b,c,d], toPlaylist: id)
    let matches = try await db.playlistMatches(id)
    let pair = PlaylistMatch(kept: a, id: b)
    check(matches == [pair, PlaylistMatch(kept: a, id: d)], "duplicates: ignore different artists")
    let accepted = try await db.removeReviewed([pair], fromPlaylist: id)
    let remaining = try await db.playlistMatches(id)
    check(accepted && remaining == [PlaylistMatch(kept: a, id: d)], "duplicates: only reviewed entries")
    try await db.remove([a], fromPlaylist: id)
    let stale = try await db.removeReviewed(Set(remaining), fromPlaylist: id)
    let snapshot = try await db.snapshot()
    let ids = snapshot.playlists.first { $0.id == id }?.entries.map(\.trackID)
    check(!stale && ids == [c, d], "duplicates: reject stale selection")
    check(snapshot.items[b] != nil, "duplicates: keep reviewed song in the library")
}

private func testOfflineQuota() {
    let gigabyte: Int64 = 1_000_000_000
    check(OfflineQuota.allCases.map(\.rawValue) == [0, 1, 2, 5, 10, 20, 50, 100], "the choices of the download limit")
    check(OfflineQuota.gb5.byteLimit == 5 * gigabyte && OfflineQuota.unlimited.byteLimit == nil, "decimal gigabytes")
    check(OfflineQuota.gb1.fits(1, beside: gigabyte - 1) && !OfflineQuota.gb1.fits(2, beside: gigabyte - 1),
          "a song may fill the limit exactly and not one byte more")
    check(!OfflineQuota.gb1.fits(1, beside: 3 * gigabyte) && OfflineQuota.unlimited.fits(.max, beside: gigabyte),
          "a lowered limit refuses, no limit never does")

    let suite = "sone-quota-tests"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    check(OfflineQuota.stored(in: defaults) == .unlimited, "unlimited without a choice")
    OfflineQuota.gb20.save(in: defaults)
    check(OfflineQuota.stored(in: defaults) == .gb20, "the choice stays")
    defaults.set(3, forKey: "downloads.limitGB")
    check(OfflineQuota.stored(in: defaults) == .unlimited, "an unknown value counts as unlimited")
    defaults.removePersistentDomain(forName: suite)

    var claims = OfflineClaims()
    let first = UUID(), second = UUID(), again = UUID()
    func claim(_ bytes: Int64, _ name: String, _ id: UUID, stored: Int64 = 0) -> Bool {
        (try? claims.claim(bytes, of: name, for: id, stored: stored, quota: .gb1)) != nil
    }
    check(claim(600_000_000, "a", first), "the first download gets its room")
    check(!claim(600_000_000, "b", second), "a second one at the same time cannot take the same room")
    check(claim(600_000_000, "a", again), "a restarted download does not stand in its own way")
    claims.release(first)
    check(!claim(600_000_000, "b", second), "the restarted one still holds the room")
    claims.release(again)
    check(!claim(600_000_000, "b", second, stored: 500_000_000), "stored songs take room as well")
    check(claim(500_000_000, "b", second, stored: 500_000_000), "released room is free again")
}

@MainActor
private func testHomeResume(_ folder: URL) async throws {
    let suite = "sone.tests.home.resume"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    defer { defaults.removePersistentDomain(forName: suite) }

    // Saved layouts from before the shelf existed.
    defaults.set(["mixes", "pins", "finds", "releases", "recent", "charts"], forKey: "home.order")
    check(HomeLayout.load(defaults).order.prefix(3).elementsEqual([.mixes, .pins, .resume]),
          "resume: new shelf goes below the pins of a saved order")
    defaults.set(["resume", "mixes", "pins"], forKey: "home.order")
    check(HomeLayout.load(defaults).order.first == .resume, "resume: a chosen place stays")

    for index in 0..<15 {
        HomeResumeLog.record("album\(index)", at: Date(timeIntervalSince1970: Double(100 + index)), in: defaults)
    }
    HomeResumeLog.record("album10", at: Date(timeIntervalSince1970: 500), in: defaults)
    let log = HomeResumeLog.load(defaults)
    check(log.count == HomeResume.limit && log.first?.album == "album10"
          && log.filter { $0.album == "album10" }.count == 1, "resume: album log is bounded and without duplicates")

    let album = LibraryAlbum(id: "album10", title: "Ten", artist: "A", trackIDs: ["1"])
    let merged = HomeResume.merge(
        playlists: [HomeResumePlay(id: "new", playedAt: 900), HomeResumePlay(id: "old", playedAt: 50)],
        log: log, albums: [album]
    )
    check(merged.map(\.playedAt) == [900, 500, 50], "resume: newest first, unknown albums left out")

    let plain = Track.picture(nil, seed: "1")
    var listed = plain
    listed.playlistID = "list"
    check(HomeResume.isQueue([plain], of: ["1"]), "resume: the queue of the album")
    check(!HomeResume.isQueue([listed], of: ["1"]), "resume: a playlist with the same songs is not the album")
    check(!HomeResume.isQueue([plain], of: ["1", "2"]) && !HomeResume.isQueue([], of: []),
          "resume: a part of the album or an empty queue does not count")

    let db = makeLibrary(folder)
    let song = try await seedOnlineTrack(db, externalID: "r1", title: "Resume", artist: "A")
    let empty = try await db.recentlyPlayedPlaylists(limit: 12)
    check(empty.isEmpty, "resume: no playlist without history")
    let first = try await db.createPlaylist("First")
    let second = try await db.createPlaylist("Second")
    let tracks = try await db.tracks([song])
    var fromFirst = tracks[0]
    fromFirst.playlistID = first
    var fromSecond = tracks[0]
    fromSecond.playlistID = second
    for (track, time) in [(fromFirst, 1000.0), (fromSecond, 2000), (fromFirst, 3000), (tracks[0], 4000)] {
        try await db.record(ListeningSession(track: track, startedAt: Date(timeIntervalSince1970: time), seconds: 60))
    }
    let plays = try await db.recentlyPlayedPlaylists(limit: 12)
    check(plays == [HomeResumePlay(id: first, playedAt: 3000), HomeResumePlay(id: second, playedAt: 2000)],
          "resume: each playlist once by its own history, plays without a source are not attributed")
    let limited = try await db.recentlyPlayedPlaylists(limit: 1)
    check(limited.map(\.id) == [first], "resume: bounded")
}

private func testOfflineQuotaFull() {
    let gigabyte: Int64 = 1_000_000_000
    check(!OfflineQuota.gb1.isFull(beside: gigabyte - 1) && OfflineQuota.gb1.isFull(beside: gigabyte),
          "quota: full only when not even a short song fits")
    check(!OfflineQuota.unlimited.isFull(beside: 100 * gigabyte), "quota: never full without a limit")

    func refusal(_ claims: OfflineClaims, stored: Int64) -> OfflineQuotaExceeded? {
        do {
            try claims.check(600_000_000, of: "b", stored: stored, quota: .gb1)
            return nil
        } catch {
            return error as? OfflineQuotaExceeded
        }
    }
    var claims = OfflineClaims()
    check(refusal(claims, stored: 500_000_000)?.isFull == false, "quota: a large song does not make the storage full")
    check(refusal(claims, stored: gigabyte)?.isFull == true, "quota: stored songs fill the storage")
    try? claims.claim(gigabyte, of: "a", for: UUID(), stored: 0, quota: .gb1)
    check(refusal(claims, stored: 0)?.isFull == false, "quota: running downloads may give their room back")
}
