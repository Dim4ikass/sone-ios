import Foundation

/// A recommendation refers to a playable library row or a catalog preview, never a copy in the library.
struct MixCandidate {
    let localID: String?
    let song: DeezerSong?
    let key: MixText.SongKey
    let score: Double
    let known: Bool
    let otherArtist: Bool
    let isEdition: Bool

    init(local: LocalMixSong, day: Int) {
        localID = local.id
        song = nil
        key = local.key
        known = true
        otherArtist = false
        isEdition = MixIdentity.isEdition(local.title)
        // Stable across launches. Rotate similarly ranked familiar tracks the next day.
        let offset = local.id.utf8.reduce(UInt64(0)) { $0 &* 131 &+ UInt64($1) }
        let rotation = (offset &* 2654435761 &+ UInt64(max(0, day)) &* 1597) % 4093
        score = local.score + Double(rotation) / 1024 + (local.offline ? 0.6 : 0)
    }

    init(song: DeezerSong, profile: MixProfile, priority: Double) {
        localID = nil
        self.song = song
        let identity = MixIdentity.key(song.artist, song.title)
        key = identity
        known = profile.recognizes(song.artist, song.title, key: identity)
        let affinity = profile.affinity[MixText.artistKey(song.artist)] ?? 0
        otherArtist = affinity == 0
        isEdition = MixIdentity.isEdition(song.title)
        score = priority + min(6, sqrt(affinity)) + 12 * TasteFeedback.weight(artist: song.artist, title: song.title)
    }
}

extension MixPicks {
    /// Playlist suggestions use the catalog part alone and apply their own fallback.
    func select(_ kind: MixKind, for profile: MixProfile, limit: Int? = nil) -> [DeezerSong] {
        rank(kind, for: profile, limit: limit, includeLocal: false).compactMap(\.song)
    }

    func rank(_ kind: MixKind, for profile: MixProfile, limit: Int? = nil,
              includeLocal: Bool = true, day: Int = 0) -> [MixCandidate] {
        let target = limit ?? kind.length
        var pool: [MixCandidate] = []
        func catalog(_ songs: [DeezerSong], bonus: Double) {
            for (index, song) in songs.enumerated() {
                guard profile.allows(artist: song.artist, title: song.title) else { continue }
                let candidate = MixCandidate(song: song, profile: profile, priority: bonus - Double(index) / 50)
                if (kind == .weekly || kind == .releases || kind == .forYou) && candidate.known { continue }
                if kind == .forYou && profile.favorites.contains(where: { $0.key == candidate.key }) { continue }
                pool.append(candidate)
            }
        }
        switch kind {
        case .forgotten:
            pool = profile.forgotten.map { MixCandidate(local: $0, day: day) }
        case .forYou:
            guard !profile.favorites.isEmpty else { return [] }
            catalog(inspired, bonus: 3)
        case .releases:
            // Album order is newest first. Date groups earn a recency bonus alongside affinity.
            let dates = Set(releases.compactMap(\.date)).sorted(by: >)
            for (place, date) in dates.enumerated() {
                catalog(releases.filter { $0.date == date }, bonus: max(0, 9 - Double(place)))
            }
            if dates.isEmpty { catalog(releases, bonus: 0) }
        default:
            if kind != .weekly, includeLocal {
                let eligible = isEmpty ? profile.offline : profile.local
                pool = eligible.map { MixCandidate(local: $0, day: day) }
            }
            catalog(familiar, bonus: 2)
            catalog(related, bonus: 5)
            catalog(inspired, bonus: 4)
        }
        // Keep the original over a remix even if a catalog listed the remix first.
        var best: [MixText.SongKey: Int] = [:]
        for (index, item) in pool.enumerated() {
            if let old = best[item.key] {
                let previous = pool[old]
                if previous.isEdition != item.isEdition {
                    if !previous.isEdition { continue }
                } else if previous.score >= item.score { continue }
            }
            best[item.key] = index
        }
        var pending = best.values.sorted {
            pool[$0].score == pool[$1].score ? $0 < $1 : pool[$0].score > pool[$1].score
        }.map { pool[$0] }
        var result: [MixCandidate] = []
        var counts: [String: Int] = [:]
        let artistLimit = kind == .daily && !includeLocal ? 5 : (kind == .flow ? 3 : 2)
        while result.count < target && !pending.isEmpty {
            let wantsKnown = kind == .flow ? result.count % 5 < 3 : result.count % 2 == 0
            let wantsNewArtist = (kind == .weekly || kind == .forYou) && result.count % 3 != 2
            func matches(_ item: MixCandidate) -> Bool {
                if wantsNewArtist { return item.otherArtist }
                if kind == .flow || kind == .daily { return item.known == wantsKnown }
                return true
            }
            var next: Int?
            for index in pending.indices {
                let item = pending[index]
                let artist = item.key.artist
                guard counts[artist, default: 0] < artistLimit, artist != result.last?.key.artist else { continue }
                if next == nil { next = index }
                if matches(item) { next = index; break }
            }
            guard let next else { break }
            let item = pending.remove(at: next)
            result.append(item)
            counts[item.key.artist, default: 0] += 1
        }
        return result
    }
}
