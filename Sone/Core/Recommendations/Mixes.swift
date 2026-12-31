import Foundation

enum MixKind: String, CaseIterable, Identifiable {
    case flow, daily, weekly, forYou, forgotten, releases
    // Only on iOS, `BackupExporter` leaves them out.
    case hipHop = "genre-hiphop", electronic = "genre-electronic", pop = "genre-pop"
    case rock = "genre-rock", chill = "genre-chill", energy = "genre-energy"

    static let personal: [MixKind] = [.flow, .daily, .weekly, .forYou, .forgotten, .releases]
    static let genres = allCases.filter { !personal.contains($0) }

    var id: String { rawValue }

    func number(in mixes: [Mix]) -> Int? {
        guard Self.genres.contains(self) else { return nil }
        return mixes.filter { Self.genres.contains($0.kind) }.firstIndex { $0.kind == self }.map { $0 + 1 }
    }

    var discovery: Bool { self == .weekly || self == .releases || self == .forYou }

    var length: Int {
        switch self {
        case .daily: return 25
        case .weekly: return 35
        case .releases: return 24
        default: return GenreMixes.length
        }
    }
}

struct Mix: Identifiable, Equatable {
    let kind: MixKind
    let tracks: [Track]
    var inspiration: String? = nil
    var seed: String? = nil
    var id: MixKind { kind }

    func removingKnown(_ known: Set<MixText.SongKey>) -> Mix? {
        guard kind.discovery, !known.isEmpty else { return self }
        let remaining = tracks.filter { !known.contains(MixIdentity.key($0.artist ?? "", $0.title)) }
        return remaining.isEmpty ? nil : Mix(kind: kind, tracks: remaining, inspiration: inspiration, seed: seed)
    }
}

/// What the catalog offers for a new version of the mixes.
struct MixPicks {
    var familiar: [DeezerSong] = []
    var related: [DeezerSong] = []
    var releases: [DeezerSong] = []

    var inspired: [DeezerSong] = []
    var isEmpty: Bool { familiar.isEmpty && related.isEmpty && releases.isEmpty && inspired.isEmpty }
}

/// The listener's local calendar day. A summer time change must not stretch today's mix into tomorrow.
struct MixCalendar {
    let today: String
    /// Releases before this day are no news any more.
    let oldest: String
    /// Days since 1970.
    let day: Int
}

extension LibraryDatabase {
    /// Schema v7 playlist triggers delete *all* mixes when even one uses fallback=1.
    /// Carry the same 15-minute retry in updated_at and leave today's selection untouched.
    func migrateMixRetries() throws {
        try open().rows("""
        UPDATE mixes SET fallback=0, updated_at=updated_at-CASE
          WHEN kind='daily' THEN 0 WHEN kind IN ('weekly','flow') THEN 20700 ELSE 85500 END
        WHERE fallback=1
        """)
    }

    /// A cache built from favorite A cannot claim it was based on B, even after relaunch.
    private func seedsMatch(_ profile: MixProfile?) throws -> Bool {
        let db = try open()
        guard let stored = try db.rows("SELECT value FROM settings WHERE key='ios:mix:seeds'").first?["value"],
              !stored.isEmpty, profile == nil || stored == profile?.favoriteIDs else { return false }
        for id in stored.split(separator: ",") {
            if try db.rows("SELECT 1 FROM favorites WHERE track_id=?", [String(id)]).isEmpty { return false }
        }
        return true
    }

    func calendar() throws -> MixCalendar {
        let row = try open().rows("""
        SELECT date('now','localtime') AS today,date('now','localtime','-6 months') AS oldest,
               unixepoch('now','localtime')/86400 AS day
        """).first
        guard let today = row?["today"], let oldest = row?["oldest"], let day = row?["day"].flatMap(Int.init) else {
            throw LibraryFailure.invalid
        }
        return MixCalendar(today: today, oldest: oldest, day: day)
    }

    func mixes(using snapshot: MixProfile? = nil) throws -> [Mix] {
        let profile = try snapshot ?? mixProfile(cached: [])
        let hidden = try hiddenMusic()
        let calendar = try calendar()
        let dormant = Set(profile.forgotten.map(\.key))
        let validSeeds = try seedsMatch(profile)
        var seen: [MixKind: Set<MixText.SongKey>] = [:]
        var tracks: [MixKind: [Track]] = [:]
        var affinity: [MixKind: Double] = [:]
        for row in try open().rows("""
        SELECT \(Self.trackColumns),m.kind,m.release_date
        FROM mix_tracks m JOIN tracks t ON t.id=m.track_id
        ORDER BY m.kind,m.position
        """) {
            guard let raw = row["kind"], let kind = MixKind(rawValue: raw), let track = Self.track(row) else { continue }
            let artist = track.artist ?? ""
            let key = MixIdentity.key(artist, track.title)
            guard !hidden.covers(artist: artist, title: track.title),
                  profile.allows(artist: artist, title: track.title) else { continue }
            // Also revalidate old caches, imported mixes and previews promoted while waiting for the catalog.
            if kind.discovery && (row["preview"] != "1" || profile.recognizes(artist, track.title, key: key)) { continue }
            if kind == .releases {
                guard let date = row["release_date"], date >= calendar.oldest, date <= calendar.today else { continue }
            }
            if kind == .forYou && !validSeeds { continue }
            if kind == .forgotten && !dormant.contains(key) { continue }
            guard seen[kind, default: []].insert(key).inserted else { continue }
            tracks[kind, default: []].append(track)
            affinity[kind, default: 0] += min(12, profile.affinity[MixText.artistKey(artist)] ?? 0)
        }
        let all = MixKind.allCases.compactMap { kind -> Mix? in
            guard let songs = tracks[kind], !songs.isEmpty else { return nil }
            let inspiration = kind == .forYou ? profile.favorites.first?.title : nil
            let seed = kind == .forYou ? profile.favorites.first?.id : nil
            return Mix(kind: kind, tracks: songs, inspiration: inspiration, seed: seed)
        }
        let genres = all.filter { $0.kind.recipe != nil }.sorted {
            affinity[$0.kind, default: 0] > affinity[$1.kind, default: 0]
        }
        return all.filter { $0.kind.recipe == nil } + genres
    }

    /// Manual refreshes, network recovery and feedback must not reshuffle an existing daily selection.
    func dueMixes(_ kinds: [MixKind], force: Bool = false, profile: MixProfile? = nil) throws -> [MixKind] {
        try migrateMixRetries()
        let db = try open()
        return try kinds.filter { kind in
            if kind == .daily {
                return try db.rows("""
                SELECT 1 FROM mixes WHERE kind='daily'
                  AND date(updated_at,'unixepoch','localtime')=date('now','localtime')
                  AND EXISTS(SELECT 1 FROM mix_tracks WHERE kind='daily')
                """).isEmpty
            }
            if force { return true }
            if kind == .forYou, try !seedsMatch(profile) { return true }
            let seconds = kind == .flow || kind == .weekly ? 21600 : 86400
            return try db.rows("""
            SELECT 1 FROM mixes WHERE kind=? AND updated_at<=unixepoch()
            AND updated_at+\(seconds)>unixepoch()
            """, [kind.rawValue]).isEmpty
        }
    }

    func mixRevision() throws -> String? {
        try open().rows("SELECT value FROM settings WHERE key='mix_revision'").first?["value"]
    }

    /// A failed provider cannot turn a discovery list into an offline playlist.
    func save(_ picks: MixPicks, as kinds: [MixKind], profile: MixProfile, revision: String?) throws -> Bool {
        let db = try open()
        let day = try calendar().day
        return try db.transaction {
            guard try mixRevision() == revision, profile.feedbackRevision == TasteFeedback.revision else { return false }
            var storedCatalog = false
            for kind in kinds {
                if kind == .daily, try dueMixes([kind]).isEmpty { continue }
                if picks.isEmpty, kind != .forgotten,
                   try !db.rows("SELECT 1 FROM mix_tracks WHERE kind=? LIMIT 1", [kind.rawValue]).isEmpty { continue }
                let ranked = picks.rank(kind, for: profile, day: day)
                if ranked.isEmpty && kind != .forgotten && !(kind == .forYou && profile.favorites.isEmpty) { continue }
                try db.rows("DELETE FROM mixes WHERE kind=?", [kind.rawValue])
                let retry = kind == .flow && picks.isEmpty ? 20700 : 0
                try db.rows("INSERT INTO mixes(kind,updated_at,fallback) VALUES(?,unixepoch()-?,0)",
                            [kind.rawValue, String(retry)])
                if kind == .forYou {
                    try db.rows("INSERT OR REPLACE INTO settings(key,value) VALUES('ios:mix:seeds',?)",
                                [profile.favoriteIDs])
                }
                var used: Set<String> = []
                for item in ranked {
                    var id = item.localID
                    if let song = item.song {
                        id = try save(song, profile: profile, in: db)
                        if id != nil { storedCatalog = true }
                    }
                    guard let id, used.insert(id).inserted else { continue }
                    try db.rows("INSERT INTO mix_tracks(kind,track_id,position,release_date) VALUES(?,?,?,?)",
                                [kind.rawValue, id, String(used.count), item.song?.date])
                }
            }
            return storedCatalog
        }
    }
}
