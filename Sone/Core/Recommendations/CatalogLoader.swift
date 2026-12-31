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
    var savedPortrait: String?
    var portrait: String? { artist?.cover ?? savedPortrait }
    var playbackTracks: [Track] { popular.isEmpty ? library : popular }
    var loadingPopular = true
    var waitingForSongs: Bool { loadingPopular && library.isEmpty }
    var complete = false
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

    /// Publish playable library rows, a resolved portrait and popular songs independently
    /// of release pagination. Each presentation can cancel its own work.
    static func artist(_ link: ArtistLink, update: @MainActor (ArtistPage) -> Void) async throws -> ArtistPage {
        let db = LibraryDatabase.shared
        guard let name = Credits.primary(link.name) else { return ArtistPage(loadingPopular: false, complete: true) }
        var page = ArtistPage()
        let saved = try await db.subscription(Credits.key(name), deezerID: link.deezerID)
        if link.deezerID == nil || link.deezerID == saved?.deezerID { page.savedPortrait = saved?.portraitURL }
        let id = link.deezerID ?? saved?.deezerID
        page.artist = await ArtistProfiles.shared.cachedArtist(named: name, id: id)
        if page.portrait != nil, !Task.isCancelled { await update(page) }
        async let lookup = ArtistProfiles.shared.artist(named: name, id: id)
        page.library = try await db.librarySongs(of: name)
        try Task.checkCancellation()
        if !NetworkStatus.shared.isOnline, !page.library.isEmpty {
            // Keep every library row and its relative play rank within each group.
            // The first play action should prefer a file that can start offline.
            let saved = Set((try? await db.downloads()) ?? [])
            let local = page.library.filter { $0.site == nil || saved.contains($0.id) }
            if !local.isEmpty {
                page.library = local + page.library.filter { $0.site != nil && !saved.contains($0.id) }
            }
            try Task.checkCancellation()
        }
        await update(page)
        do {
            if let artist = try await lookup {
                try Task.checkCancellation()
                if page.artist != artist {
                    page.artist = artist
                    await update(page)
                }
                async let top = Deezer.top(artist.id, limit: 30)
                async let releases = Deezer.releases(artist.id, pages: 3)
                async let related = Deezer.related(artist.id, limit: 20)
                if let songs = try? await top {
                    try Task.checkCancellation()
                    if !songs.isEmpty { page.popular = try await tracks(songs) }
                } else {
                    page.isOffline = true
                }
                try Task.checkCancellation()
                page.loadingPopular = false
                await update(page)
                if let albums = try? await releases {
                    try Task.checkCancellation()
                    let today = try await db.calendar().today
                    page.releases = Deezer.newestFirst(albums.filter { ($0.date ?? "") <= today })
                }
                if let similar = try? await related {
                    try Task.checkCancellation()
                    let hidden = try await db.hiddenMusic()
                    page.related = similar.filter { !hidden.artists.contains(MixText.artistKey($0.name)) }
                }
            }
        } catch let error as LibraryFailure {
            throw error
        } catch {
            page.isOffline = true
        }
        try Task.checkCancellation()
        page.loadingPopular = false
        page.complete = true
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
