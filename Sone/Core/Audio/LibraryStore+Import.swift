import Foundation

/// Where the songs of a pasted list go.
enum ImportTarget: Equatable {
    /// The name of a new playlist. Another list with this name adds to it.
    case playlist(String)
    case favorites
}

enum ImportReport: Equatable {
    case playlist(PlaylistImportResult)
    case favorites(added: Int, total: Int)
    /// A whole account: its playlists with all their songs, and the songs that are new in the favorites.
    case profile(name: String, playlists: Int, songs: Int, favorites: Int)

    /// The only playlist it went to.
    var playlistID: String? {
        if case .playlist(let result) = self { return result.playlistID }
        return nil
    }
}

/// Playlists and songs from elsewhere. The library stays usable while the network answers, only the last step, the
/// saving, lets other changes wait.
extension LibraryStore {
    /// - Parameter link: A playlist, an album or a song on YouTube, SoundCloud, Spotify, Deezer or VK.
    func importPlaylist(link: String) async -> PlaylistImportResult? {
        var isLong = false
        // The songs of VK are looked for one by one.
        if case .vk = PlaylistLink(link) { isLong = true }
        return await importPlaylist(isAnnounced: isLong) { progress in
            try await PlaylistImporter.load(link, progress: progress)
        }
    }

    /// - Parameter csv: A file from Exportify. The one with the liked songs goes to the favorites, not to a playlist, and a
    ///   message says so.
    func importList(csv: URL) async -> ImportReport? {
        let isLiked = LikedSongs.isName(csv.lastPathComponent)
        let report = await importing(isAnnounced: isLiked) { _ in
            try await Task.detached(priority: .userInitiated) { try PlaylistImporter.load(csv: csv) }.value
        } save: { db, playlist in
            guard isLiked else { return .playlist(try await db.save(playlist)) }
            return .favorites(added: try await db.addFavorites(playlist.tracks), total: playlist.tracks.count)
        }
        if case .playlist(let result) = report { importedPlaylist = result }
        return report
    }

    /// - Parameter zip: All playlists of an account from Exportify. The liked songs go to the favorites.
    func importProfile(zip: URL) async -> ImportReport? {
        await importing { _ in
            try await Task.detached(priority: .userInitiated) { try PlaylistImporter.load(zip: zip) }.value
        } save: { db, profile in
            for (number, playlist) in profile.playlists.enumerated() {
                _ = try await db.save(playlist)
                self.importProgress = Double(number + 1) / Double(profile.playlists.count + 1)
            }
            let favorites = profile.liked.isEmpty ? 0 : try await db.addFavorites(profile.liked)
            return .profile(
                name: profile.name, playlists: profile.playlists.count,
                songs: profile.playlists.reduce(0) { $0 + $1.tracks.count }, favorites: favorites
            )
        }
    }

    /// - Parameter text: One song per line, or the content of an M3U file.
    func importSongs(_ text: String, to target: ImportTarget) async -> ImportReport? {
        await importing { progress in
            let lines = await Task.detached(priority: .userInitiated) { VKAndTextImporter.songs(in: text) }.value
            guard !lines.isEmpty else { throw PlaylistImportFailure.noNames }
            var name = ""
            if case .playlist(let title) = target { name = title }
            return try await PlaylistImporter.playlist(lines, key: "text:" + name.lowercased(), title: name, progress: progress)
        } save: { db, playlist in
            switch target {
            case .playlist:
                return .playlist(try await db.save(playlist))
            case .favorites:
                return .favorites(added: try await db.addFavorites(playlist.tracks), total: playlist.listed ?? playlist.tracks.count)
            }
        }
    }

    // MARK: - Steps

    typealias ImportProgress = @Sendable (Double) async -> Void

    private func importPlaylist(
        isAnnounced: Bool = false, _ load: (@escaping ImportProgress) async throws -> ImportedPlaylist
    ) async -> PlaylistImportResult? {
        let report = await importing(isAnnounced: isAnnounced, load) { db, playlist in .playlist(try await db.save(playlist)) }
        guard case .playlist(let result) = report else { return nil }
        importedPlaylist = result
        return result
    }

    /// One import at a time. Returns nil when nothing was saved, `playlistError` then says why.
    /// - Parameter isAnnounced: It takes so long that the user may be somewhere else when it ends.
    private func importing<Content>(
        isAnnounced: Bool = true,
        _ load: (@escaping ImportProgress) async throws -> Content,
        save: (LibraryDatabase, Content) async throws -> ImportReport
    ) async -> ImportReport? {
        guard !isBusy, !isImporting else { return nil }
        let id = UUID()
        importID = id
        importProgress = nil
        importedPlaylist = nil
        playlistError = nil
        defer {
            if importID == id {
                importID = nil
                importProgress = nil
            }
        }
        do {
            let content = try await load { [weak self] value in await self?.show(value, of: id) }
            // After a reset the songs belong to a library that is gone.
            guard importID == id else { return nil }
            var report: ImportReport?
            guard await change({ report = try await save($0, content) }) else {
                problem = nil
                playlistError = .libraryFailure
                return nil
            }
            fillCovers()
            if isAnnounced, let report { onImport?(report) }
            return report
        } catch {
            if importID == id { playlistError = Self.message(for: error) }
            return nil
        }
    }

    /// Answers come in any order, the bar only moves forward.
    private func show(_ value: Double, of id: UUID) {
        guard importID == id else { return }
        importProgress = max(importProgress ?? 0, value)
    }

    private static func message(for error: Error) -> L10nKey {
        switch error {
        case PlaylistImportFailure.link: return .playlistLinkUnsupported
        case PlaylistImportFailure.file: return .playlistFileInvalid
        case PlaylistImportFailure.empty: return .playlistEmpty
        case PlaylistImportFailure.blocked: return .playlistBlocked
        case PlaylistImportFailure.noNames: return .songListEmpty
        case OnlineFailure.rateLimited: return .playlistRateLimited
        case is URLError: return .errorOffline
        case is LibraryFailure: return .libraryFailure
        default: return .playlistImportFailed
        }
    }
}
