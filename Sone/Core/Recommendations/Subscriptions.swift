import Foundation

struct Subscription: Identifiable, Equatable {
    let key: String
    let name: String
    let deezerID: Int64?
    let cover: String?
    var id: String { key }
}

/// A new release in the feed.
struct FollowedRelease: Identifiable, Equatable {
    let release: DeezerRelease
    let artist: String
    let artistID: Int64?
    let isUnread: Bool
    var id: Int64 { release.id }
}

/// An artist whose releases are looked up: followed, or played often.
struct WatchedArtist {
    let key: String
    let name: String
    var deezerID: Int64?
    let isSubscribed: Bool
}

extension LibraryDatabase {
    // MARK: - Subscriptions

    func subscriptions() throws -> [Subscription] {
        try open().rows("""
        SELECT artist_key,name,deezer_id,cover_url FROM artist_subscriptions ORDER BY subscribed_at DESC,rowid DESC
        """).compactMap(Self.subscription)
    }

    /// Matches by name or by the Deezer artist, whatever the spelling.
    func subscription(_ key: String, deezerID: Int64?) throws -> Subscription? {
        try open().rows("""
        SELECT artist_key,name,deezer_id,cover_url FROM artist_subscriptions
        WHERE artist_key=?1 OR deezer_id=?2 ORDER BY artist_key!=?1 LIMIT 1
        """, [key, deezerID.map(String.init)]).first.flatMap(Self.subscription)
    }

    private static func subscription(_ row: SQLRow) -> Subscription? {
        guard let key = row["artist_key"], let name = row["name"] else { return nil }
        return Subscription(key: key, name: name, deezerID: row["deezer_id"].flatMap(Int64.init), cover: row["cover_url"])
    }

    /// Works without the network too. The feed looks the artist up later.
    func subscribe(_ name: String, deezerID: Int64?, cover: String?) throws {
        guard let name = Credits.primary(name) else { throw LibraryFailure.invalid }
        let key = Credits.key(name)
        guard try subscription(key, deezerID: deezerID) == nil else { return }
        try open().rows("""
        INSERT INTO artist_subscriptions(artist_key,name,deezer_id,cover_url) VALUES(?,?,?,?)
        ON CONFLICT(artist_key) DO NOTHING
        """, [key, name, deezerID.map(String.init), cover])
    }

    func unsubscribe(_ key: String) throws {
        try open().rows("DELETE FROM artist_subscriptions WHERE artist_key=?", [Credits.key(key)])
    }

    // MARK: - Library

    func credits() throws -> Credits {
        Credits(try open().rows("""
        SELECT artist FROM tracks GROUP BY artist ORDER BY min(preview),count(*) DESC,artist
        """).compactMap { $0["artist"] })
    }

    /// Playable songs of an artist in the library, joint tracks included. The most played come first.
    func librarySongs(of name: String) throws -> [Track] {
        let key = Credits.key(name)
        let credits = try credits()
        return try open().rows("""
        SELECT \(Self.trackColumns) FROM tracks t WHERE t.preview=0
        ORDER BY (SELECT count(*) FROM play_history h WHERE h.track_id=t.id) DESC,t.year DESC,t.title COLLATE NOCASE,t.id
        """).filter { credits.split($0["artist"] ?? "").contains { Credits.key($0) == key } }.compactMap(Self.track)
    }

    // MARK: - Feed of new releases

    /// Followed artists, then the five that are played most often.
    func watchedArtists(profile: MixProfile) throws -> [WatchedArtist] {
        var list = try subscriptions().map {
            WatchedArtist(key: $0.key, name: $0.name, deezerID: $0.deezerID, isSubscribed: true)
        }
        for name in try favoriteArtists(profile: profile).prefix(5) where !list.contains(where: { $0.key == Credits.key(name) }) {
            list.append(WatchedArtist(key: Credits.key(name), name: name, deezerID: nil, isSubscribed: false))
        }
        for index in list.indices where list[index].deezerID == nil {
            list[index].deezerID = try open().rows(
                "SELECT deezer_id FROM artist_release_checks WHERE artist_key=?", [list[index].key]
            ).first?["deezer_id"].flatMap(Int64.init)
        }
        return list
    }

    /// Songs from playlists without mixes, disliked songs and artists do not count, the same as in the mixes.
    private func favoriteArtists(profile: MixProfile) throws -> [String] {
        let credits = try credits()
        var plays: [String: (count: Int, name: String)] = [:]
        for row in try open().rows("""
        SELECT t.artist,t.title,count(*) AS plays FROM play_history h JOIN tracks t ON t.id=h.track_id
        LEFT JOIN playlists p ON p.id=h.source_playlist_id
        WHERE coalesce(p.exclude_from_mixes,0)=0 GROUP BY t.id
        """) {
            guard let artist = row["artist"], let count = row["plays"].flatMap(Int.init),
                  profile.allows(artist: artist, title: row["title"] ?? "") else { continue }
            for name in credits.split(artist) where !profile.excluded.contains(Credits.key(name)) {
                plays[Credits.key(name), default: (0, name)].count += count
            }
        }
        return plays.values.sorted { ($1.count, $0.name) < ($0.count, $1.name) }.map(\.name)
    }

    /// Artists to ask about now: new ones first, then those that have waited longest. Each one again after six hours.
    /// - Parameter force: All of them, whenever they were checked last.
    func dueArtists(_ watched: [WatchedArtist], force: Bool = false) throws -> [WatchedArtist] {
        let db = try open()
        let due = try watched.enumerated().compactMap { place, artist -> (last: Int64, place: Int, artist: WatchedArtist)? in
            guard let row = try db.rows("""
            SELECT checked_at,(checked_at+21600<=unixepoch() OR checked_at>unixepoch()) AS due
            FROM artist_release_checks WHERE artist_key=?
            """, [artist.key]).first else { return (0, place, artist) }
            return force || row["due"] == "1" ? (Int64(row["checked_at"] ?? "") ?? 0, place, artist) : nil
        }
        // Deezer allows 50 requests in five seconds. The rest waits for the next time.
        return due.sorted { ($0.last, $0.place) < ($1.last, $1.place) }.prefix(20).map(\.artist)
    }

    /// - Parameter found: Nil when Deezer does not know the artist.
    func save(_ found: (artist: DeezerArtist, releases: [DeezerRelease])?, for watched: WatchedArtist) throws {
        let db = try open()
        try db.transaction {
            let isFirst = try db.rows("SELECT 1 FROM artist_release_checks WHERE artist_key=?", [watched.key]).isEmpty
            let id = found?.artist.id ?? watched.deezerID
            try db.rows("""
            INSERT INTO artist_release_checks(artist_key,deezer_id,checked_at) VALUES(?,?,unixepoch())
            ON CONFLICT(artist_key) DO UPDATE SET deezer_id=excluded.deezer_id,checked_at=excluded.checked_at
            """, [watched.key, id.map(String.init)])
            guard let found else { return }
            try db.rows("""
            UPDATE artist_subscriptions SET deezer_id=coalesce(deezer_id,?),cover_url=coalesce(?,cover_url) WHERE artist_key=?
            """, [String(found.artist.id), found.artist.cover, watched.key])
            for release in found.releases where release.type != "compile" {
                guard let date = release.date else { continue }
                // The first look at an artist finds half a year of releases. Only the last week is news.
                try db.rows("""
                INSERT INTO artist_releases_cache(artist_key,release_id,title,cover_url,record_type,release_date,unread)
                SELECT ?1,?2,?3,?4,?5,?6,(?7='0' OR ?6>=date('now','-7 days'))
                 AND NOT EXISTS(SELECT 1 FROM artist_releases_cache WHERE release_id=?2 AND unread=0)
                WHERE ?6 BETWEEN date('now','-6 months') AND date('now')
                ON CONFLICT(artist_key,release_id) DO UPDATE SET
                 title=excluded.title,cover_url=excluded.cover_url,release_date=excluded.release_date
                """, [watched.key, String(release.id), release.title, release.cover, release.type, date, isFirst ? "1" : "0"])
            }
        }
    }

    /// Forgets artists that nobody watches any more, and releases that are older than half a year.
    func cleanReleases(watched: [WatchedArtist]) throws {
        let keys = String(decoding: try JSONEncoder().encode(watched.map(\.key)), as: UTF8.self)
        let db = try open()
        try db.transaction {
            for table in ["artist_releases_cache", "artist_release_checks"] {
                try db.rows("""
                DELETE FROM \(table) WHERE artist_key NOT IN (SELECT value FROM json_each(?))
                AND artist_key NOT IN (SELECT artist_key FROM artist_subscriptions)
                """, [keys])
            }
            try db.rows("DELETE FROM artist_releases_cache WHERE release_date<date('now','-6 months')")
        }
    }

    /// Strictly from new to old.
    func releaseFeed(watched: [WatchedArtist], limit: Int = 100) throws -> [FollowedRelease] {
        let artists = Dictionary(watched.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        var seen: Set<Int64> = []
        var feed: [FollowedRelease] = []
        for row in try open().rows("""
        SELECT release_id,title,artist_key,cover_url,release_date,record_type,unread FROM artist_releases_cache
        WHERE release_date BETWEEN date('now','-6 months') AND date('now') ORDER BY release_date DESC,release_id DESC
        """) where feed.count < limit {
            // A joint release belongs to several artists, but is one piece of news.
            guard let id = row["release_id"].flatMap(Int64.init), let artist = artists[row["artist_key"] ?? ""],
                  seen.insert(id).inserted else { continue }
            let release = DeezerRelease(
                id: id, title: row["title"] ?? "", cover: row["cover_url"], date: row["release_date"],
                type: row["record_type"] ?? "album"
            )
            feed.append(FollowedRelease(
                release: release, artist: artist.name, artistID: artist.deezerID, isUnread: row["unread"] == "1"
            ))
        }
        return feed
    }

    func markRead(_ release: Int64) throws {
        try open().rows("UPDATE artist_releases_cache SET unread=0 WHERE unread=1 AND release_id=?", [String(release)])
    }

    func markAllRead() throws {
        try open().rows("UPDATE artist_releases_cache SET unread=0 WHERE unread=1")
    }
}
