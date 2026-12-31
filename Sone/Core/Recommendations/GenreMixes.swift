import Foundation

/// Where the songs of a genre or a mood come from.
struct GenreRecipe {
    /// Artists with one of these genres of Deezer belong here.
    let genres: Set<Int64>
    /// Stations that the editors of Deezer keep. The charts are full of Christmas songs in December.
    let stations: [Int64]
    /// Artists whose radio stands for a style that has no station.
    var artists: [Int64] = []
    /// Chart to use when the stations are silent.
    let chart: Int64
    /// For YouTube, when Deezer has nothing at all.
    let query: String
}

extension MixKind {
    /// Nil for the mixes that follow the listener alone.
    var recipe: GenreRecipe? {
        switch self {
        case .flow, .daily, .weekly, .forYou, .forgotten, .releases:
            return nil
        case .hipHop:
            return GenreRecipe(genres: [116], stations: [30991], chart: 116, query: "hip hop rap official audio")
        case .electronic:
            // 125722472 is Kordhell: his radio is phonk.
            return GenreRecipe(
                genres: [106], stations: [30621], artists: [125_722_472], chart: 106, query: "phonk electronic official audio"
            )
        case .pop:
            return GenreRecipe(genres: [132], stations: [31061], chart: 132, query: "pop official audio")
        case .rock:
            return GenreRecipe(genres: [152, 85, 464], stations: [42182, 30771], chart: 152, query: "indie rock official audio")
        case .chill:
            // R&B, soul, jazz and folk.
            return GenreRecipe(
                genres: [165, 169, 129, 466], stations: [40822, 41602], chart: 165, query: "chill lofi official audio"
            )
        case .energy:
            return GenreRecipe(genres: [113], stations: [648, 30951, 37031], chart: 113, query: "workout edm official audio")
        }
    }
}

/// Mixes by genre: what the favorite artists of a genre lead to, in turn with the stations of Deezer. Only numbers and
/// names of artists are sent.
enum GenreMixes {
    static let length = 30
    /// A mix is no album of one artist.
    private static let songsPerArtist = 3
    private static let artistCount = 8
    private static let artistsPerMix = 3

    /// - Returns: Nothing for a genre that no source had enough songs for. Its last mix stays.
    static func load(_ kinds: [MixKind], for profile: MixProfile) async throws -> [MixKind: [OnlineTrack]] {
        let favorites = try await favorites(of: profile)
        // Every radio is asked for once, although an artist can belong to more than one mix.
        let wanted = favorites.filter { artist in kinds.contains { $0.recipe?.genres.isDisjoint(with: artist.genres) == false } }
        let radios = try await wanted.concurrentMap(limit: 3) { artist in
            (artist.genres, await ask { try await Deezer.radio(artist.id, limit: 40).map(\.track) } ?? [])
        }
        let catalogs = try await kinds.concurrentMap(limit: 3) { kind in (kind, await catalog(of: kind)) }
        try Task.checkCancellation()

        var result: [MixKind: [OnlineTrack]] = [:]
        // Shared by all mixes, so that they differ and so do their covers.
        var seen: Set<MixText.SongKey> = []
        for (kind, catalog) in catalogs {
            guard let genres = kind.recipe?.genres else { continue }
            let personal = radios.filter { !$0.0.isDisjoint(with: genres) }.prefix(artistsPerMix).map(\.1)
            let songs = blend(inTurn(personal), catalog, seen: &seen, profile: profile)
            if !songs.isEmpty { result[kind] = songs }
        }
        return result
    }

    /// One song from the taste of the listener, one from the catalog.
    static func blend(
        _ personal: [OnlineTrack], _ catalog: [OnlineTrack], seen: inout Set<MixText.SongKey>, profile: MixProfile
    ) -> [OnlineTrack] {
        var personal = ranked(personal, for: profile)[...]
        var catalog = ranked(catalog, for: profile)[...]
        var counts: [String: Int] = [:]
        var result: [OnlineTrack] = []
        while result.count < length {
            let next = result.count % 2 == 0 ? personal.popFirst() ?? catalog.popFirst() : catalog.popFirst() ?? personal.popFirst()
            guard let song = next else { break }
            let key = MixIdentity.key(song.artist, song.title)
            guard counts[key.artist, default: 0] < songsPerArtist, profile.allows(artist: song.artist, title: song.title),
                  seen.insert(key).inserted else { continue }
            counts[key.artist, default: 0] += 1
            result.append(song)
        }
        return result
    }

    /// Keep a station's original order among equally fitting records.
    private static func ranked(_ songs: [OnlineTrack], for profile: MixProfile) -> [OnlineTrack] {
        let weighted = songs.enumerated().map { index, song -> (Int, OnlineTrack, Double) in
            let artist = MixText.artistKey(song.artist)
            let feedback = TasteFeedback.weight(artist: song.artist, title: song.title)
            let taste = min(5, sqrt(profile.affinity[artist] ?? 0)) + feedback * 10
            return (index, song, taste - (MixIdentity.isEdition(song.title) ? 2 : 0))
        }
        return weighted.sorted { ($1.2, $0.0) < ($0.2, $1.0) }.map { $0.1 }
    }

    // MARK: - Sources

    private struct Favorite {
        let id: Int64
        let genres: Set<Int64>
    }

    /// The artists that are heard most, with the genres of their albums.
    private static func favorites(of profile: MixProfile) async throws -> [Favorite] {
        try await Array(profile.artists.prefix(artistCount)).concurrentMap(limit: 3) { name -> Favorite? in
            guard let id = await ask({ try await Deezer.artistID(name) }) ?? nil,
                  let genres = await ask({ try await Deezer.genres(ofArtist: id) }) else { return nil }
            return Favorite(id: id, genres: genres)
        }.compactMap { $0 }
    }

    private static func catalog(of kind: MixKind) async -> [OnlineTrack] {
        guard let recipe = kind.recipe else { return [] }
        var lists: [[OnlineTrack]] = []
        for station in recipe.stations {
            lists.append(await ask { try await Deezer.songs(ofStation: station, limit: 60).map(\.track) } ?? [])
        }
        for artist in recipe.artists {
            lists.append(await ask { try await Deezer.radio(artist, limit: 40).map(\.track) } ?? [])
        }
        let songs = inTurn(lists)
        if songs.count >= length { return songs }
        let chart = await ask { try await Deezer.trendingSongs(genre: recipe.chart, limit: 50).map(\.track) } ?? []
        if !(songs + chart).isEmpty { return songs + chart }
        // Neither clips nor mixes of an hour.
        return (await ask { try await YouTube.shared.search(recipe.query) } ?? []).filter { 90...480 ~= $0.duration }
    }

    /// The first of each list, then the second of each.
    private static func inTurn(_ lists: [[OnlineTrack]]) -> [OnlineTrack] {
        (0..<(lists.map(\.count).max() ?? 0)).flatMap { place in
            lists.compactMap { $0.indices.contains(place) ? $0[place] : nil }
        }
    }

    /// Nil when it did not work out, also after the attempts of `RequestLimiter`.
    private static func ask<T>(_ request: () async throws -> T) async -> T? {
        try? await request()
    }
}

extension Deezer {
    /// The genres of at least a quarter of the latest albums. An artist has no genre of its own.
    static func genres(ofArtist id: Int64) async throws -> Set<Int64> {
        let found = try await rows("artist/\(id)/albums", limit: 40).compactMap { $0["genre_id"].int }.filter { $0 > 0 }
        let counts = Dictionary(found.map { ($0, 1) }, uniquingKeysWith: +)
        return Set(counts.filter { $0.value * 4 >= found.count }.keys)
    }

    /// Other songs each time.
    static func songs(ofStation id: Int64, limit: Int) async throws -> [DeezerSong] {
        try await rows("radio/\(id)/tracks", limit: limit).compactMap { song($0, album: $0["album"]) }
    }
}

extension LibraryDatabase {
    /// Writes nothing when a playlist or a dislike has changed since `revision`.
    func save(_ mixes: [MixKind: [OnlineTrack]], profile: MixProfile, revision: String?) throws {
        let db = try open()
        try db.transaction {
            guard try mixRevision() == revision, profile.feedbackRevision == TasteFeedback.revision else { return }
            for (kind, songs) in mixes {
                try db.rows("DELETE FROM mixes WHERE kind=?", [kind.rawValue])
                try db.rows("INSERT INTO mixes(kind,updated_at,fallback) VALUES(?,unixepoch(),0)", [kind.rawValue])
                var used: Set<String> = []
                for song in songs {
                    // A song of the library stays the one that is there.
                    let known = profile.known[MixText.key(song.artist, song.title)]
                    guard let id = try known ?? insert([song], isPreview: true, into: db).first,
                          used.insert(id).inserted else { continue }
                    try db.rows("INSERT INTO mix_tracks(kind,track_id,position) VALUES(?,?,?)",
                                [kind.rawValue, id, String(used.count)])
                }
            }
        }
    }
}
