import Foundation

/// Playlists: made by the user, changed by the user, or brought from elsewhere.
extension LibraryStore {
    func playlist(_ id: String) -> LibraryPlaylist? { data.playlists.first { $0.id == id } }

    // MARK: - Changes by the user

    /// Returns the ID of the new playlist, or nil when it could not be saved.
    func createPlaylist(_ title: String, with tracks: [String] = []) async -> String? {
        // A second tap must not make a second playlist.
        guard !isBusy, let title = Self.name(title) else { return nil }
        var id: String?
        let isDone = await change { db in
            let list = try await db.createPlaylist(title)
            try await db.add(tracks, toPlaylist: list)
            id = list
        }
        return isDone ? id : nil
    }

    func renamePlaylist(_ id: String, to title: String) async {
        guard let title = Self.name(title) else { return }
        await change { try await $0.renamePlaylist(id, to: title) }
    }

    func deletePlaylist(_ id: String) async {
        await change { try await $0.deletePlaylist(id) }
    }

    @discardableResult
    func add(_ tracks: [String], toPlaylist id: String) async -> Bool {
        await change { try await $0.add(tracks, toPlaylist: id) }
    }

    @discardableResult
    func remove(_ tracks: Set<String>, fromPlaylist id: String) async -> Bool {
        await change { try await $0.remove(tracks, fromPlaylist: id) }
    }

    /// - Parameter tracks: All songs of the playlist in their new order.
    func reorder(_ tracks: [String], inPlaylist id: String) async {
        // The list on screen has the new order already and must not jump back while the library saves it.
        if let index = data.playlists.firstIndex(where: { $0.id == id }) {
            let entries = Dictionary(data.playlists[index].entries.map { ($0.trackID, $0) }) { first, _ in first }
            data.playlists[index].entries = tracks.compactMap { entries[$0] }
        }
        await change { try await $0.reorder(tracks, inPlaylist: id) }
    }

    private static func name(_ title: String) -> String? {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? nil : title
    }

    // MARK: - Playlists from elsewhere

    /// - Parameter link: A playlist, an album or a song on YouTube, SoundCloud, Spotify or Deezer.
    func importPlaylist(link: String) async -> PlaylistImportResult? {
        await importPlaylist { try await PlaylistImporter.load(link) }
    }

    /// - Parameter csv: A file from Exportify.
    func importPlaylist(csv: URL) async -> PlaylistImportResult? {
        await importPlaylist {
            try await Task.detached(priority: .userInitiated) { try PlaylistImporter.load(csv: csv) }.value
        }
    }

    private func importPlaylist(_ load: () async throws -> ImportedPlaylist) async -> PlaylistImportResult? {
        guard !isBusy else { return nil }
        isBusy = true
        defer { isBusy = false }
        importedPlaylist = nil
        playlistError = nil
        do {
            let result = try await db.save(await load())
            data = try await db.snapshot()
            importedPlaylist = result
            fillCovers()
            return result
        } catch {
            playlistError = Self.message(for: error)
            return nil
        }
    }

    private static func message(for error: Error) -> L10nKey {
        switch error {
        case PlaylistImportFailure.link: return .playlistLinkUnsupported
        case PlaylistImportFailure.file: return .playlistFileInvalid
        case PlaylistImportFailure.empty: return .playlistEmpty
        case OnlineFailure.rateLimited: return .playlistRateLimited
        case is URLError: return .errorOffline
        case is LibraryFailure: return .libraryFailure
        default: return .playlistImportFailed
        }
    }
}
