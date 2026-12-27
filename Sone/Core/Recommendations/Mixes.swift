import Foundation

enum MixKind: String, CaseIterable, Identifiable {
    case daily, weekly, releases
    // Only on iOS, `BackupExporter` leaves them out.
    case hipHop = "genre-hiphop", electronic = "genre-electronic", pop = "genre-pop"
    case rock = "genre-rock", chill = "genre-chill", energy = "genre-energy"

    static let personal: [MixKind] = [.daily, .weekly, .releases]
    static let genres = allCases.filter { !personal.contains($0) }

    var id: String { rawValue }

    func number(in mixes: [Mix]) -> Int? {
        guard Self.genres.contains(self) else { return nil }
        return mixes.filter { Self.genres.contains($0.kind) }.firstIndex { $0.kind == self }.map { $0 + 1 }
    }

    /// Days until the next version, number of songs.
    fileprivate var days: Int { self == .weekly ? 7 : 1 }
    fileprivate var length: Int {
        switch self {
        case .daily: return 25
        case .weekly: return 35
        case .releases: return 24
        default: return GenreMixes.length
        }
    }
}

struct Mix: Identifiable {
    let kind: MixKind
    let tracks: [Track]
    var id: MixKind { kind }
}

/// What the catalog offers for a new version of the mixes.
struct MixPicks {
    var familiar: [DeezerSong] = []
    var related: [DeezerSong] = []
    var releases: [DeezerSong] = []

    func select(_ kind: MixKind, for profile: MixProfile, limit: Int? = nil) -> [DeezerSong] {
        let target = limit ?? kind.length
        // The weekly mix starts behind the songs of the daily one and wraps for small catalogs.
        func ordered(_ songs: [DeezerSong], daily: Int) -> ArraySlice<DeezerSong> {
            let start = kind == .weekly ? min(daily, songs.count) : 0
            return (songs[start...] + songs[..<start])[...]
        }
        var familiar = ordered(self.familiar, daily: 13)
        var related = ordered(self.related, daily: 12)
        var releases = self.releases[...]
        var seen: Set<MixText.SongKey> = []
        var result: [DeezerSong] = []
        while result.count < target {
            // Half discoveries in the daily mix, three quarters in the weekly one.
            let wantsFamiliar = kind == .daily ? result.count % 2 == 0 : result.count % 4 == 3
            let song: DeezerSong?
            if kind == .releases {
                song = releases.popFirst()
            } else if wantsFamiliar {
                song = familiar.popFirst() ?? related.popFirst()
            } else {
                song = related.popFirst() ?? familiar.popFirst()
            }
            guard let song else { break }
            if kind == .releases && profile.heard.contains(MixText.key(song.artist, song.title)) { continue }
            if profile.allows(artist: song.artist, title: song.title),
               seen.insert(MixText.key(song.artist, song.title)).inserted {
                result.append(song)
            }
        }
        return result
    }
}

extension MixPicks {
    /// - Parameters:
    ///   - top: Load songs for the daily and the weekly mix.
    ///   - fresh: Load new releases.
    static func load(for profile: MixProfile, top: Bool, fresh: Bool, calendar: MixCalendar) async throws -> MixPicks {
        var seen: Set<Int64> = []
        var seeds: [Int64] = []
        for id in try await Array(profile.artists.prefix(7)).concurrentMap(limit: 4, { try await Deezer.artistID($0) }) {
            if let id, seeds.count < 4, seen.insert(id).inserted { seeds.append(id) }
        }
        var neighbors: [Int64] = []
        for artists in try await seeds.concurrentMap(limit: 4, { try await Deezer.related($0, limit: 16) }) {
            var added = 0
            for artist in artists where added < 2 && neighbors.count < 6 {
                let name = MixText.artistKey(artist.name)
                if !profile.excluded.contains(name), !profile.artists.contains(name), seen.insert(artist.id).inserted {
                    neighbors.append(artist.id)
                    added += 1
                }
            }
        }

        var picks = MixPicks()
        if top {
            picks.familiar = try await songs(of: seeds, day: calendar.day)
            picks.related = try await songs(of: neighbors, day: calendar.day)
        }
        if fresh {
            let found = try await (seeds + neighbors).concurrentMap(limit: 4) { try await Deezer.releases($0) }
            var visited: Set<Int64> = []
            let releases = Deezer.newestFirst(found.flatMap { $0 }.filter { release in
                guard let date = release.date, release.type != "compile" else { return false }
                return date >= calendar.oldest && date <= calendar.today && visited.insert(release.id).inserted
            })
            picks.releases = try await Array(releases.prefix(12))
                .concurrentMap(limit: 4) { try await Deezer.songs(of: $0, limit: 3) }
                .flatMap { $0 }
        }
        return picks
    }

    /// One song of each artist after the other instead of one artist's top list first.
    private static func songs(of artists: [Int64], day: Int) async throws -> [DeezerSong] {
        let lists = try await artists.concurrentMap(limit: 4) { try await Deezer.top($0, limit: 20) }
        return (0..<20).flatMap { place in
            lists.compactMap { list in list.count > place ? list[(place + day % list.count) % list.count] : nil }
        }
    }
}

/// Dates as SQLite sees them, in UTC.
struct MixCalendar {
    let today: String
    /// Releases before this day are no news any more.
    let oldest: String
    /// Days since 1970.
    let day: Int
}

extension LibraryDatabase {
    func calendar() throws -> MixCalendar {
        let row = try open().rows("""
        SELECT date('now') AS today,date('now','-6 months') AS oldest,unixepoch()/86400 AS day
        """).first
        guard let today = row?["today"], let oldest = row?["oldest"], let day = row?["day"].flatMap(Int.init) else {
            throw LibraryFailure.invalid
        }
        return MixCalendar(today: today, oldest: oldest, day: day)
    }

    func mixes() throws -> [Mix] {
        let hidden = try hiddenMusic()
        var tracks: [String: [Track]] = [:]
        var known: [String: Int] = [:]
        for row in try open().rows("""
        SELECT \(Self.trackColumns),m.kind,t.artist IN (SELECT artist FROM tracks WHERE preview=0) AS known
        FROM mix_tracks m JOIN tracks t ON t.id=m.track_id
        WHERE m.kind != 'releases' OR m.track_id NOT IN (
            SELECT track_id FROM play_history WHERE listened_sec > 0 AND track_id IS NOT NULL
        )
        ORDER BY m.kind,m.position
        """) {
            guard let kind = row["kind"], let track = Self.track(row),
                  !hidden.covers(artist: track.artist ?? "", title: track.title) else { continue }
            tracks[kind, default: []].append(track)
            if row["known"] == "1" { known[kind, default: 0] += 1 }
        }
        let all = MixKind.allCases.compactMap { kind in tracks[kind.rawValue].map { Mix(kind: kind, tracks: $0) } }
        // The genres with the most songs of known artists come first, the others keep their order.
        let genres = all.enumerated().filter { $0.element.kind.recipe != nil }
            .map { (place: $0.offset, mix: $0.element, known: known[$0.element.kind.rawValue] ?? 0) }
            .sorted { ($1.known, $0.place) < ($0.known, $1.place) }
        return all.filter { $0.kind.recipe == nil } + genres.map(\.mix)
    }

    /// A mix without songs from the internet is tried again after a quarter of an hour.
    func dueMixes(_ kinds: [MixKind]) throws -> [MixKind] {
        let db = try open()
        return try kinds.filter { kind in
            try db.rows("""
            SELECT 1 FROM mixes WHERE kind=?
            AND updated_at+CASE WHEN fallback THEN 900 ELSE \(kind.days * 86400) END>unixepoch()
            """, [kind.rawValue]).isEmpty
        }
    }

    func mixRevision() throws -> String? {
        try open().rows("SELECT value FROM settings WHERE key='mix_revision'").first?["value"]
    }

    /// Writes nothing when a playlist or a dislike has changed since `revision`: `picks` do not know about it.
    func save(_ picks: MixPicks, as kinds: [MixKind], profile: MixProfile, revision: String?) throws -> Bool {
        let db = try open()
        return try db.transaction {
            guard try mixRevision() == revision else { return false }
            for kind in kinds {
                let songs = picks.select(kind, for: profile)
                try db.rows("DELETE FROM mixes WHERE kind=?", [kind.rawValue])
                try db.rows("INSERT INTO mixes(kind,updated_at,fallback) VALUES(?,unixepoch(),?)",
                            [kind.rawValue, songs.isEmpty ? "1" : "0"])
                var used: Set<String> = []
                func add(_ id: String, date: String?) throws {
                    guard used.insert(id).inserted else { return }
                    try db.rows("INSERT INTO mix_tracks(kind,track_id,position,release_date) VALUES(?,?,?,?)",
                                [kind.rawValue, id, String(used.count), date])
                }
                for song in songs {
                    if let id = try save(song, profile: profile, in: db) { try add(id, date: song.date) }
                }
                guard songs.isEmpty || kind != .releases else { continue }
                // Without the network, and for a short list, what is on the device fills the mix.
                let ids = profile.offline
                let start = kind == .weekly ? ids.count / 2 : kind == .releases ? ids.count / 3 : 0
                for id in ids[start...] + ids[..<start] where used.count < kind.length { try add(id, date: nil) }
            }
            return true
        }
    }
}
