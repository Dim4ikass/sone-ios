import Foundation

/// How the recommendations name an artist or a song. The keys are stored in the database and shared with
/// the Windows version, so they must not change.
enum MixText {
    struct SongKey: Hashable {
        let artist: String
        let title: String

        /// Unit separator: cannot appear in a tag that a person typed.
        var stored: String { "\(artist)\u{1F}\(title)" }
    }

    /// The first name of "A, B".
    static func artistKey(_ credit: String) -> String {
        (credit.components(separatedBy: ", ").first ?? credit).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Every credited artist, not only the first one.
    static func artistKeys(_ credit: String) -> [String] {
        credit.components(separatedBy: ", ").map(artistKey).filter { !$0.isEmpty }
    }

    static func key(_ artist: String, _ title: String) -> SongKey {
        SongKey(artist: artistKey(artist), title: title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }
}

/// What recommendations must never show. The library and own playlists do not ask here.
struct HiddenMusic {
    var artists: Set<String> = []
    var songs: Set<String> = []

    func covers(artist: String, title: String) -> Bool {
        (!artists.isEmpty && MixText.artistKeys(artist).contains(where: artists.contains))
            || (!songs.isEmpty && songs.contains(MixText.key(artist, title).stored))
    }
}

/// The taste of the listener, derived from favorites, playlists and history. It never leaves the device.
struct MixProfile {
    /// Best first.
    var artists: [String] = []
    /// Artists that appear only in playlists without mixes.
    var excluded: Set<String> = []
    var blocked: Set<MixText.SongKey> = []
    var heard: Set<MixText.SongKey> = []
    /// Songs of the library that can be played here.
    var known: [MixText.SongKey: String] = [:]
    /// Songs that play without the network.
    var offline: [String] = []
    var hidden = HiddenMusic()

    func allows(artist: String, title: String) -> Bool {
        let key = MixText.key(artist, title)
        return !excluded.contains(key.artist) && !blocked.contains(key) && !hidden.covers(artist: artist, title: title)
    }
}

extension LibraryDatabase {
    func hiddenMusic() throws -> HiddenMusic {
        var hidden = HiddenMusic()
        for row in try open().rows("SELECT entity_type,key FROM disliked_recommendations") {
            guard let key = row["key"] else { continue }
            if row["entity_type"] == "artist" { hidden.artists.insert(key) } else { hidden.songs.insert(key) }
        }
        return hidden
    }

    /// - Parameter cached: Names of the tracks in `AudioStreamCache`.
    func mixProfile(cached: [String]) throws -> MixProfile {
        var profile = MixProfile()
        profile.hidden = try hiddenMusic()
        let json = String(decoding: try JSONEncoder().encode(cached), as: UTF8.self)
        let rows = try open().rows("""
        WITH membership AS (
         SELECT track_id, max(p.exclude_from_mixes=0) AS included
         FROM playlist_tracks JOIN playlists p ON p.id=playlist_id GROUP BY track_id
        ), plays AS (
         SELECT track_id, sum(min(listened_sec,240)/60.0) AS weight
         FROM play_history h LEFT JOIN playlists p ON p.id=h.source_playlist_id
         WHERE coalesce(p.exclude_from_mixes,0)=0 GROUP BY track_id
        ), rated AS (
         SELECT \(Self.trackColumns),included,weight,
          (f.track_id IS NOT NULL)*8 + (s.id IS NOT NULL)*3 +
          coalesce(included,0) + min(20,coalesce(weight,0)) AS score,
          t.source||':'||t.external_id IN (SELECT value FROM json_each(?)) AS cached
         FROM tracks t
         LEFT JOIN membership m ON m.track_id=t.id
         LEFT JOIN favorites f ON f.track_id=t.id
         LEFT JOIN plays h ON h.track_id=t.id
         LEFT JOIN saved s ON s.kind='artist' AND s.id='artist-'||t.artist
         WHERE t.preview=0
        )
        SELECT *,(present OR coalesce(cached,0)) AS offline FROM rated ORDER BY offline DESC,score DESC,id
        """, [json])

        var scores: [String: Double] = [:]
        var local: [(id: String, key: MixText.SongKey, isIncluded: Bool)] = []
        for row in rows {
            guard let id = row["id"], let title = row["title"] else { throw LibraryFailure.invalid }
            let artist = row["artist"] ?? ""
            // A disliked track must neither return nor shape the taste.
            guard !profile.hidden.covers(artist: artist, title: title) else { continue }
            let key = MixText.key(artist, title)
            if (Double(row["weight"] ?? "") ?? 0) > 0 { profile.heard.insert(key) }
            guard row["included"] != "0" else {
                profile.excluded.formUnion(MixText.artistKeys(artist))
                profile.blocked.insert(key)
                continue
            }
            let score = Double(row["score"] ?? "") ?? 0
            if score > 0 {
                for name in MixText.artistKeys(artist) { scores[name, default: 0] += score }
            }
            let isOffline = row["offline"] == "1"
            guard score > 0 || isOffline, profile.known[key] == nil, Self.track(row) != nil else { continue }
            profile.known[key] = id
            if isOffline { local.append((id, key, row["included"] == "1")) }
        }
        profile.excluded = profile.excluded.filter { scores[$0] == nil }.union(profile.hidden.artists)
        // Prefer material from playlists. Files on their own also work.
        let hasPlaylist = local.contains(where: \.isIncluded)
        profile.offline = local
            .filter { song in
                (song.isIncluded || !hasPlaylist) && !profile.excluded.contains(song.key.artist)
                    && !profile.blocked.contains(song.key)
            }
            .map(\.id)
        profile.artists = scores.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
        return profile
    }

    /// Songs of the catalog become previews, unless the library has them.
    func store(_ songs: [DeezerSong], profile: MixProfile) throws -> [String] {
        let db = try open()
        return try db.transaction { try songs.compactMap { try save($0, profile: profile, in: db) } }
    }

    func save(_ song: DeezerSong, profile: MixProfile, in db: SQLite) throws -> String? {
        if let known = profile.known[MixText.key(song.artist, song.title)] { return known }
        return try db.rows("""
        INSERT INTO tracks(source,external_id,source_url,title,artist,album,duration_sec,cover_url,format,preview)
        VALUES('deezer',?1,'https://www.deezer.com/track/'||?1,?2,?3,?4,?5,?6,'',1)
        ON CONFLICT(source,external_id) DO UPDATE SET cover_url=coalesce(cover_url,excluded.cover_url),
        generic_cover=CASE WHEN cover_url IS NULL AND excluded.cover_url IS NOT NULL THEN 0 ELSE generic_cover END
        RETURNING id
        """, [String(song.id), song.title, song.artist, song.album, String(song.duration), song.cover]).first?["id"]
    }
}
