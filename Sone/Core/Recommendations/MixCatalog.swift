import Foundation

/// Only a small selection of artist names and public catalog IDs cross the network boundary.
/// Titles, votes, play counts, timestamps and playlist membership are never part of a request.
extension MixPicks {
    static func load(for profile: MixProfile, top: Bool, fresh: Bool, calendar: MixCalendar) async throws -> MixPicks {
        var picks = MixPicks()
        if profile.artists.isEmpty {
            // A new installation still has discoveries. Genre radio supplies additional starting points.
            if top {
                picks.related = try await Deezer.trendingSongs(genre: 0, limit: 50)
            }
            return picks
        }
        let favoriteNames = profile.favorites.map { MixText.artistKey($0.artist) }
        var names: [String] = []
        for name in Array(profile.artists.prefix(4)) + favoriteNames + Array(profile.artists.prefix(7)) {
            if !name.isEmpty, !profile.excluded.contains(name), !names.contains(name) { names.append(name) }
        }
        let found = try await names.concurrentMap(limit: 4) { name in
            (name, try? await Deezer.artistID(name))
        }
        var seen: Set<Int64> = []
        var seeds: [Int64] = [], favorites: [Int64] = []
        for (name, id) in found {
            guard let id else { continue }
            if favoriteNames.contains(name), !favorites.contains(id) { favorites.append(id) }
            if seeds.count < 5, seen.insert(id).inserted { seeds.append(id) }
        }
        guard !seeds.isEmpty else { throw OnlineFailure.unavailable }
        let related = try await seeds.concurrentMap(limit: 4) { (try? await Deezer.related($0, limit: 16)) ?? [] }
        var neighbors: [Int64] = []
        for list in related {
            var added = 0
            let start = list.isEmpty ? 0 : calendar.day % min(6, list.count)
            for artist in list[start...] + list[..<start] where added < 2 && neighbors.count < 8 {
                let name = MixText.artistKey(artist.name)
                guard !profile.excluded.contains(name), profile.affinity[name] == nil,
                      !names.contains(name), seen.insert(artist.id).inserted else { continue }
                neighbors.append(artist.id)
                added += 1
            }
        }
        if top {
            picks.familiar = try await songs(of: seeds, day: calendar.day)
            picks.related = try await songs(of: neighbors, day: calendar.day)
            let stations = try await favorites.concurrentMap(limit: 3) { (try? await Deezer.radio($0, limit: 30)) ?? [] }
            picks.inspired = interleave(stations, day: calendar.day)
        }
        if fresh {
            let found = try await (seeds + neighbors).concurrentMap(limit: 4) { (try? await Deezer.releases($0)) ?? [] }
            var visited: Set<Int64> = []
            let releases = Deezer.newestFirst(found.flatMap { $0 }.filter { release in
                guard let date = release.date, release.type != "compile" else { return false }
                return date >= calendar.oldest && date <= calendar.today && visited.insert(release.id).inserted
            })
            picks.releases = try await Array(releases.prefix(12))
                .concurrentMap(limit: 4) { (try? await Deezer.songs(of: $0, limit: 3)) ?? [] }
                .flatMap { $0 }
        }
        try Task.checkCancellation()
        if picks.isEmpty { throw OnlineFailure.unavailable }
        return picks
    }

    private static func songs(of artists: [Int64], day: Int) async throws -> [DeezerSong] {
        let lists = try await artists.concurrentMap(limit: 4) { (try? await Deezer.top($0, limit: 20)) ?? [] }
        return interleave(lists, day: day)
    }

    private static func interleave(_ lists: [[DeezerSong]], day: Int) -> [DeezerSong] {
        let counts = lists.map(\.count)
        let rounds = counts.max() ?? 0
        var songs: [DeezerSong] = []
        songs.reserveCapacity(counts.reduce(0, +))
        for place in 0..<rounds {
            for list in lists where place < list.count {
                let offset = day % list.count
                let index = (place + offset) % list.count
                songs.append(list[index])
            }
        }
        return songs
    }
}
