// Real SQLite and a synthetic offline catalog. No network or personal data.
import Foundation

private func sample(_ id: Int, _ artist: String, _ title: String, date: String? = nil) -> DeezerSong {
    DeezerSong(id: Int64(id), artist: artist, title: title, album: "Album", cover: nil, duration: 200, date: date)
}

func testMixQuality(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder.appendingPathComponent("mix-quality"))
    let base = MixIdentity.key("Beyoncé, Guest", "Night")
    for suffix in [" (DJ Remix)", " - Live in Rome", " (Sped Up)", " [2024 Remastered]", " - 2009 Remaster",
                   " (Nightcore)", " (Extended Mix)", " (Instrumental)", " (ускоренная)", " - Slowed + Reverb"] {
        check(MixIdentity.key("Beyonce", "Night" + suffix) == base, "editions: \(suffix)")
    }
    check(MixIdentity.key("Someone", "Night") != base && MixIdentity.key("A", "Live Forever") != MixIdentity.key("A", "Forever")
          && MixText.key("A", "Night (Live)") != MixText.key("A", "Night"), "preserve real titles and search keys")

    try await db.sync("test") { journal in
        try journal.db.script("""
        WITH RECURSIVE seq(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM seq WHERE i<50000)
        INSERT INTO tracks(id,source,external_id,source_url,title,artist,album,duration_sec,format,preview)
        SELECT i,'deezer','lib'||i,'https://www.deezer.com/track/'||i,'Song '||i,'Act '||i,'Album',200,'',0 FROM seq;
        INSERT INTO favorites(track_id,added_at) SELECT id,id FROM tracks WHERE id<=20;
        INSERT INTO playlists(id,title) VALUES('weak','Collection');
        INSERT INTO playlist_tracks(playlist_id,track_id,position) VALUES('weak',21,1);
        INSERT INTO play_history(track_id,started_at,listened_sec)
        VALUES(22,unixepoch()-1,2),(23,unixepoch()-1,195),(24,unixepoch()-70*86400,195),
              (25,unixepoch()-80*86400,180),(25,unixepoch()-79*86400,180),(25,unixepoch()-78*86400,180),
              (26,unixepoch()-300,180),(26,unixepoch()-200,180),(26,unixepoch()-100,180);
        WITH edges(id,days) AS (VALUES(27,50),(28,59),(29,60),(30,61)), repeats(ago) AS (VALUES(0),(1),(2))
        INSERT INTO play_history(track_id,started_at,listened_sec)
        SELECT id,unixepoch()-(days+ago)*86400,175 FROM edges CROSS JOIN repeats;
        """)
    }
    let profile = try await db.mixProfile(cached: [])
    check(profile.library.count == 50000 && profile.known.count == 50000, "50k profile includes even unsampled titles")
    let scores = profile.affinity
    check((scores["act 1"] ?? 0) > (scores["act 21"] ?? 0) && scores["act 22"] == nil,
          "favorites outweigh playlist placement, a technical stop has no taste signal")
    check((scores["act 26"] ?? 0) > (scores["act 23"] ?? 0) && (scores["act 23"] ?? 0) > (scores["act 24"] ?? 0),
          "replaying and recent listening outrank a comparable old listen")
    let fresh = (1...72).map { sample($0, "New \($0 % 24)", "Fresh \($0)") }
    let saved = sample(81, "Act 50000", "Song 50000 (Remix)")
    let old = sample(82, "Act 25", "Song 25 - Live")
    let liked = sample(83, "Act 1", "Song 1")
    let source = sample(84, "Neighbor", "Deep cut")
    let picks = MixPicks(familiar: [saved, old, liked], related: fresh, inspired: [source, liked])
    let flow = picks.rank(.flow, for: profile)
    let ratio = Double(flow.filter { !$0.known }.count) / Double(max(1, flow.count))
    check(flow.count == 30 && (0.35...0.45).contains(ratio), "flow mixes familiar material with 40 percent discoveries")
    check(Set(flow.map(\.key)).count == flow.count && Set(flow.map(\.key.artist)).count >= 12
          && zip(flow, flow.dropFirst()).allSatisfy { $0.0.key.artist != $0.1.key.artist },
          "flow diversity: no adjacent artist and no duplicate recordings")
    let discoveries = picks.select(.weekly, for: profile)
    check(discoveries.count == 35 && !discoveries.contains(saved) && !discoveries.contains(old) && !discoveries.contains(liked),
          "discoveries reject saved and heard tracks under new source IDs and version titles")
    check(picks.select(.forYou, for: profile) == [source] && picks.select(.forYou, for: MixProfile()).isEmpty,
          "for you requires a concrete favorite and uses only its radio")
    check(Set(picks.rank(.forgotten, for: profile).compactMap(\.localID)) == ["25", "29", "30"],
          "forgotten requires three plays and 60 days, excludes 50 and 59, includes 60 and 61")
    check(MixPicks().rank(.weekly, for: profile).isEmpty && MixPicks().rank(.releases, for: profile).isEmpty,
          "an empty discovery pool stays empty")
    let baseSong = sample(90, "Person", "Same song")
    let remix = sample(91, "Person", "Same song (Live)")
    check(MixPicks(related: [remix, baseSong]).select(.weekly, for: profile) == [baseSong],
          "prefer the unmodified recording")
    let date = try await db.calendar()
    let newest = sample(92, "New Band", "Newest", date: date.today)
    let older = sample(93, "New Band 2", "Prior", date: date.oldest)
    check(MixPicks(releases: [older, newest]).select(.releases, for: profile).first == newest,
          "release date ranks equally fitting records")
    let revision = try await db.mixRevision()
    let savedMix = try await db.save(picks, as: MixKind.personal, profile: profile, revision: revision)
    let cached = try await db.mixes(using: profile)
    let due = try await db.dueMixes(MixKind.personal, force: true)
    check(savedMix && !due.contains(.daily) && due.contains(.flow), "manual refresh keeps the local calendar day's list")
    let cachedIDs = cached.first { $0.kind == .weekly }?.tracks.map(\.id) ?? []
    _ = try await db.save(MixPicks(), as: [.weekly], profile: profile, revision: revision)
    let retained = try await db.mixes(using: profile)
    check(!cachedIDs.isEmpty && retained.first { $0.kind == .weekly }?.tracks.map(\.id) == cachedIDs,
          "offline refresh keeps a valid discovery cache")
    let count = try await db.sync("test") { journal in
        try journal.db.rows("SELECT count(*) AS n FROM tracks WHERE preview=0").first?["n"]
    }
    check(count == "50000", "recommendation previews do not grow the library")
    _ = try await db.sync("test") { journal in
        try journal.db.rows("UPDATE mixes SET updated_at=unixepoch('now','-2 days') WHERE kind='daily'")
    }
    let tomorrow = try await db.dueMixes([.daily])
    check(tomorrow == [.daily], "daily renews across local date boundaries")
    testMixFeedback()
    try await testMixCache(folder)
}

private func testMixCache(_ folder: URL) async throws {
    let db = LibraryDatabase(folder: folder.appendingPathComponent("mix-cache"))
    try await db.sync("test") { journal in
        try journal.db.script("""
        WITH RECURSIVE seq(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM seq WHERE i<514)
        INSERT INTO tracks(id,source,external_id,source_url,title,artist,album,duration_sec,format,preview)
        SELECT i,'deezer','lib'||i,'https://www.deezer.com/track/'||i,'Local '||i,'Act '||i,'Album',200,'',0 FROM seq;
        INSERT INTO favorites(track_id,added_at) SELECT id,id FROM tracks WHERE id<=512;
        INSERT INTO playlists(id,title) VALUES('edits','Edits');
        """)
    }
    let profile = try await db.mixProfile(cached: ["deezer:lib513"])
    let revision = try await db.mixRevision()
    let offline = MixPicks()
    check(profile.local.count == 512 && !profile.local.contains { $0.id == "513" }
          && offline.rank(.flow, for: profile).first?.localID == "513"
          && offline.rank(.daily, for: profile).first?.localID == "513", "offline sampling precedes the online candidate limit")
    let accepted = try await db.save(offline, as: [.flow, .daily], profile: profile, revision: revision)
    check(!accepted, "offline fallback is not a successful feedback refresh")
    let due = try await db.dueMixes([.daily, .flow])
    check(due.isEmpty, "offline selections keep a retry window and today's list")
    try await db.sync("test") { journal in
        try journal.db.script("""
        INSERT INTO playlist_tracks(playlist_id,track_id,position) VALUES('edits',1,1);
        UPDATE mixes SET fallback=1,updated_at=unixepoch()-901;
        """)
    }
    let migrated = try await db.dueMixes([.flow])
    check(migrated == [.flow], "legacy fallback retries after 15 minutes without keeping v7's destructive flag")
    try await db.add(["2"], toPlaylist: "edits")
    let retained = try await db.mixes(using: profile)
    check(retained.first { $0.kind == .daily }?.tracks.map(\.id) == ["513"],
          "normal playlist edits keep the daily selection including pre-upgrade fallback")

    let hidden = try await db.dislike("513", blockArtist: false)
    let removed = try await db.mixes(using: profile)
    check(!removed.contains { $0.kind == .daily }, "hidden tracks leave the daily view")
    let variant = Track(id: "other", source: .online(OnlineReference(site: .deezer, id: "other")),
                        title: "Local 513 (Live)", artist: "Act 513", duration: 200, coverName: nil)
    check(hidden.first?.covers(variant) == true, "unhide also finds an alternate edition")
    try await db.removeDislikes(hidden)
    let restored = try await db.mixes(using: profile)
    check(restored == retained, "undo restores the exact order of the stored selections")

    let inspired = MixPicks(inspired: [sample(7000, "Neighbor", "For one favorite")])
    let nextRevision = try await db.mixRevision()
    _ = try await db.save(inspired, as: [.forYou], profile: profile, revision: nextRevision)
    let initial = try await db.mixes(using: profile)
    check(initial.first { $0.kind == .forYou }?.seed == profile.favorites.first?.id, "cache records its actual favorite source")
    if let id = profile.favorites.first?.id { _ = try await db.toggleFavorite(id) }
    let changed = try await db.mixProfile(cached: [])
    let invalid = try await db.mixes(using: changed)
    let needsRefresh = try await db.dueMixes([.forYou], profile: changed)
    check(!invalid.contains { $0.kind == .forYou } && needsRefresh == [.forYou],
          "changing a favorite never reattributes the previous cache to another favorite")
    let undo = TasteFeedback.rate(artist: "Synthetic listener", title: "Test", more: false)
    let stale = try await db.save(inspired, as: [.forYou], profile: changed, revision: nextRevision)
    let restoredVote = undo()
    check(!stale && restoredVote, "feedback changes reject stale responses and allow undo")
}

private func testMixFeedback() {
    let artist = "Synthetic \(UUID().uuidString)"
    let focused = sample(101, artist, "Rated")
    let other = sample(102, "Second", "Other")
    let profile = MixProfile()
    let undoMore = TasteFeedback.rate(artist: artist, title: focused.title, more: true)
    check(profile.feedbackRevision != TasteFeedback.revision
          && MixPicks(related: [other, focused]).select(.weekly, for: profile).first == focused,
          "more like this invalidates stale refresh and promotes the exact track")
    check(undoMore(), "undo positive synthetic feedback")
    let undoLess = TasteFeedback.rate(artist: artist, title: focused.title, more: false)
    check(MixPicks(related: [focused, other]).select(.weekly, for: profile).first == other,
          "less like this lowers a track without hiding it")
    check(TasteFeedback.weight(artist: artist, title: "Rated (Live)") == -1
          && TasteFeedback.weight(artist: "Another " + artist, title: "Rated (Live)") == 0,
          "feedback follows editions for this artist only")
    check(MixIdentity.originalTitle("Überall (Nightcore)") == "Überall", "edition search preserves display spelling")
    check(undoLess(), "undo negative synthetic feedback")
    check(TasteFeedback.weight(artist: artist, title: "Rated (Live)") == 0, "undo covers other editions")
}
