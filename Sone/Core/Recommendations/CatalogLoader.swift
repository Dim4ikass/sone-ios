import Foundation

/// Everything on the page of an artist.
struct ArtistPage {
    /// Nil when Deezer does not know the artist or cannot be reached.
    var artist: DeezerArtist?
    var popular: [Track] = []
    /// From new to old.
    var releases: [DeezerRelease] = []
    var related: [DeezerArtist] = []
    var library: [Track] = []
    /// Deezer did not answer.
    var isOffline = false
}

enum CatalogLoader {
    static func playlists(in lists: [LibraryPlaylist], containing tracks: [Track]) async -> [LibraryPlaylist] {
        let ids = Set(tracks.map(\.id))
        return lists.filter { list in
            !Task.isCancelled && list.entries.contains { ids.contains($0.trackID) }
        }
    }

    static func artist(_ link: ArtistLink) async throws -> ArtistPage {
        let db = LibraryDatabase.shared
        guard let name = Credits.primary(link.name) else { return ArtistPage() }
        var page = ArtistPage()
        page.library = try await db.librarySongs(of: name)
        var id = link.deezerID
        if id == nil { id = try await db.subscription(Credits.key(name), deezerID: nil)?.deezerID }
        do {
            guard let found = try await Deezer.catalog(name, id: id, today: db.calendar().today) else { return page }
            let hidden = try await db.hiddenMusic()
            page.artist = found.artist
            page.releases = found.releases
            page.related = found.related.filter { !hidden.artists.contains(MixText.artistKey($0.name)) }
            page.popular = try await tracks(found.popular)
        } catch is LibraryFailure {
            throw LibraryFailure.invalid
        } catch {
            page.isOffline = true
        }
        return page
    }

    static func tracks(of release: DeezerRelease) async throws -> [Track] {
        try await tracks(Deezer.songs(of: release, limit: 100))
    }

    static func tracks(_ songs: [DeezerSong]) async throws -> [Track] {
        let db = LibraryDatabase.shared
        let profile = try await db.mixProfile(cached: [])
        var seen: Set<String> = []
        return try await db.tracks(db.store(songs, profile: profile)).filter { seen.insert($0.id).inserted }
    }
}
