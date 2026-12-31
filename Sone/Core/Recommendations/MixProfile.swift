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

/// Recommendation-only identity. Search and the portable stored keys keep each edition intact.
enum MixIdentity {
    private static let markers = #"remix|rework|remaster(?:ed)?|radio edit|live|sped(?:[\s-]*up)?|slowed|nightcore|"#
        + #"acoustic|extended(?: mix)?|instrumental|ремикс|лайв|ускоренная|замедленная|инструментал"#
    private static let edition = try? NSRegularExpression(
        pattern: #"(?i)(?:\s*[\[(]|\s+[-–—:]\s*)(?=[^()\[\]]*\b(?:\#(markers))\b).*"#
            + #"|\s+(?:\d{4}\s+)?(?:\#(markers))(?:\s+\d{4})?$"#
    )

    static func isEdition(_ title: String) -> Bool {
        edition?.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)) != nil
    }

    static func originalTitle(_ title: String) -> String {
        let clean = edition?.stringByReplacingMatches(in: title, range: NSRange(title.startIndex..., in: title),
                                                       withTemplate: "") ?? title
        let trimmed = clean.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? title : trimmed
    }

    static func key(_ artist: String, _ title: String) -> MixText.SongKey {
        let name = artist.contains(",") || artist.contains(" ") ? Credits.primary(artist) ?? artist : artist
        let bare = SongText.bareTitle(originalTitle(title))
        return MixText.SongKey(artist: SongText.words(name).joined(separator: " "),
                               title: bare.isEmpty ? SongText.fold(title) : bare)
    }
}

/// What recommendations must never show. The library and own playlists do not ask here.
struct HiddenMusic {
    var artists: Set<String> = []
    var songs: Set<String> = []
    var editions: Set<MixText.SongKey> = []

    func covers(artist: String, title: String) -> Bool {
        (!artists.isEmpty && MixText.artistKeys(artist).contains(where: artists.contains))
            || (!editions.isEmpty && editions.contains(MixIdentity.key(artist, title)))
            || (!songs.isEmpty && songs.contains(MixText.key(artist, title).stored))
    }
}

struct LocalMixSong {
    let id: String
    let artist: String
    let title: String
    let key: MixText.SongKey
    let score: Double
    let favorite: Bool
    let forgotten: Bool
    let offline: Bool
}

/// The taste of the listener, derived from favorites, playlists and history. It never leaves the device.
struct MixProfile {
    /// Best first.
    var artists: [String] = []
    /// Artists that appear only in playlists without mixes.
    var excluded: Set<String> = []
    var blocked: Set<MixText.SongKey> = []
    var blockedEditions: Set<MixText.SongKey> = []
    var heard: Set<MixText.SongKey> = []
    /// Songs of the library that can be played here.
    var known: [MixText.SongKey: String] = [:]
    var hidden = HiddenMusic()
    var library: Set<MixText.SongKey> = []
    var local: [LocalMixSong] = []
    var offline: [LocalMixSong] = []
    var forgotten: [LocalMixSong] = []
    var favorites: [LocalMixSong] = []
    var favoriteIDs: String { favorites.map(\.id).joined(separator: ",") }
    var affinity: [String: Double] = [:]
    var feedbackRevision = TasteFeedback.revision

    func recognizes(_ artist: String, _ title: String, key: MixText.SongKey) -> Bool {
        if library.contains(key) { return true }
        let exact = MixText.key(artist, title)
        return known[exact] != nil || heard.contains(exact)
    }

    func allows(artist: String, title: String) -> Bool {
        let key = MixText.key(artist, title)
        return !excluded.contains(key.artist) && !blocked.contains(key)
            && (blockedEditions.isEmpty || !blockedEditions.contains(MixIdentity.key(artist, title)))
            && !hidden.covers(artist: artist, title: title)
    }
}

extension LibraryDatabase {
    func hiddenMusic() throws -> HiddenMusic {
        var hidden = HiddenMusic()
        for row in try open().rows("SELECT entity_type,key,artist,title FROM disliked_recommendations") {
            guard let key = row["key"] else { continue }
            if row["entity_type"] == "artist" { hidden.artists.insert(key) }
            else {
                hidden.songs.insert(key)
                hidden.editions.insert(MixIdentity.key(row["artist"] ?? "", row["title"] ?? ""))
            }
        }
        return hidden
    }

    /// - Parameter cached: Names of the tracks in `AudioStreamCache`.
    func mixProfile(cached: [String]) throws -> MixProfile {
        try migrateMixRetries()
        var profile = MixProfile()
        profile.hidden = try hiddenMusic()
        let json = String(decoding: try JSONEncoder().encode(cached), as: UTF8.self)
        var scores: [String: Double] = [:], placements: [String: Double] = [:]
        var songs: [LocalMixSong] = []
        // A short interruption is neither a play vote nor a dislike. Decay the last fortnight separately.
        try open().forEachRow("""
        WITH membership AS (
          SELECT track_id,max(p.exclude_from_mixes=0) AS included
          FROM playlist_tracks JOIN playlists p ON p.id=playlist_id GROUP BY track_id
        ), plays AS (
          SELECT h.track_id,max(h.started_at) AS last_played,
            sum(h.listened_sec>=max(12,min(90,t.duration_sec*0.65))) AS repeats,
            sum(min(h.listened_sec,240)/90.0) AS minutes,
            sum(CASE WHEN h.started_at>=unixepoch()-14*86400 THEN min(h.listened_sec,180)/90.0 ELSE 0 END) AS recent
          FROM play_history h JOIN tracks t ON t.id=h.track_id
          LEFT JOIN playlists p ON p.id=h.source_playlist_id
          WHERE coalesce(p.exclude_from_mixes,0)=0
            AND h.listened_sec>=max(10,min(30,t.duration_sec*0.4)) GROUP BY h.track_id
        )
        SELECT \(Self.trackColumns),included,repeats,minutes,recent,
          last_played<=unixepoch()-60*86400 AS dormant,
          f.track_id IS NOT NULL AS favorite,s.id IS NOT NULL AS followed,
          t.source||':'||t.external_id IN (SELECT value FROM json_each(?)) AS cached
        FROM tracks t
        LEFT JOIN membership m ON m.track_id=t.id
        LEFT JOIN favorites f ON f.track_id=t.id
        LEFT JOIN plays h ON h.track_id=t.id
        LEFT JOIN saved s ON s.kind='artist' AND s.id='artist-'||t.artist
        WHERE t.preview=0 OR f.track_id IS NOT NULL OR included IS NOT NULL
          OR EXISTS(SELECT 1 FROM play_history ph WHERE ph.track_id=t.id)
        ORDER BY t.id
        """, [json]) { row in
            guard let id = row["id"], let title = row["title"] else { throw LibraryFailure.invalid }
            let artist = row["artist"] ?? ""
            let identity = MixIdentity.key(artist, title)
            profile.library.insert(identity)
            guard !profile.hidden.covers(artist: artist, title: title) else { return }
            let key = MixText.key(artist, title)
            if row["minutes"] != nil { profile.heard.insert(key) }
            guard row["included"] != "0" else {
                profile.excluded.formUnion(MixText.artistKeys(artist))
                profile.blocked.insert(key)
                profile.blockedEditions.insert(identity)
                return
            }
            let favorite = row["favorite"] == "1"
            let plays = Int(row["repeats"] ?? "") ?? 0
            let duration = min(9, Double(row["minutes"] ?? "") ?? 0)
            let recent = min(6, Double(row["recent"] ?? "") ?? 0)
            let feedback = TasteFeedback.weight(artist: artist, title: title)
            let repeated = min(7, Double(max(0, plays - 1)) * 1.75)
            let score = (favorite ? 10.0 : 0) + duration + recent + repeated + feedback * 14
            let placement = (row["included"] == "1" ? 0.3 : 0) + (row["followed"] == "1" ? 2.0 : 0)
            if score != 0 || placement > 0 {
                for name in MixText.artistKeys(artist) {
                    scores[name, default: 0] += score
                    placements[name] = min(2, placements[name, default: 0] + placement)
                }
            }
            guard Self.track(row) != nil else { return }
            let offline = row["present"] == "1" || row["cached"] == "1"
            if profile.known[key] == nil || offline { profile.known[key] = id }
            guard score + placement > 0 || (offline && score >= 0) else { return }
            songs.append(LocalMixSong(id: id, artist: artist, title: title, key: identity, score: score + placement,
                                      favorite: favorite, forgotten: plays >= 3 && row["dormant"] == "1", offline: offline))
        }
        profile.affinity = scores.merging(placements, uniquingKeysWith: +).filter { $0.value > 0 }
        profile.excluded = profile.excluded.filter { profile.affinity[$0] == nil }.union(profile.hidden.artists)
        profile.artists = profile.affinity.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
        var favoriteArtists: Set<String> = []
        for song in songs.sorted(by: { ($1.score, $0.id) < ($0.score, $1.id) }) {
            guard !profile.blockedEditions.contains(song.key), !profile.excluded.contains(MixText.artistKey(song.artist)) else { continue }
            if profile.local.count < 512 { profile.local.append(song) }
            if song.offline && profile.offline.count < 512 { profile.offline.append(song) }
            if song.forgotten, profile.forgotten.count < 256 { profile.forgotten.append(song) }
            if song.favorite, !song.key.artist.isEmpty, profile.favorites.count < 4,
               favoriteArtists.insert(song.key.artist).inserted { profile.favorites.append(song) }
        }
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
