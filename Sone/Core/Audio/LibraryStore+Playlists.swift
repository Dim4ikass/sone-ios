import UIKit

/// Playlists: made and changed by the user. What comes from elsewhere is in `LibraryStore+Import.swift`.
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
        let cover = playlist(id)?.customCover
        if await change({ try await $0.deletePlaylist(id) }), let cover { PlaylistCoverStore.delete(cover) }
    }

    enum CoverChange {
        case unchanged
        /// Back to the cover that is made from the songs.
        case automatic
        /// A square picture.
        case picture(UIImage)
    }

    /// Returns false when it could not be saved.
    func editPlaylist(_ id: String, title: String, note: String, cover: CoverChange) async -> Bool {
        let title = Self.name(title)
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var new: String?
        if case .picture(let image) = cover {
            new = await Task.detached(priority: .userInitiated) { try? PlaylistCoverStore.save(image) }.value
            guard new != nil else { return false }
        }
        let path = new
        var old: String?
        let isDone = await change { db in
            if let title { try await db.renamePlaylist(id, to: title) }
            try await db.saveNote(note, ofPlaylist: id)
            if case .unchanged = cover { return }
            old = try await db.saveCover(path, ofPlaylist: id)
        }
        // Whichever cover is not used any more.
        if let unused = isDone ? old : new { PlaylistCoverStore.delete(unused) }
        return isDone
    }

    @discardableResult
    func add(_ tracks: [String], toPlaylist id: String) async -> Bool {
        await change { try await $0.add(tracks, toPlaylist: id) }
    }

    @discardableResult
    func remove(_ tracks: Set<String>, fromPlaylist id: String) async -> Bool {
        var removed: LibraryRemoval?
        let success = await change { removed = try await $0.remove(tracks, fromPlaylist: id) }
        if success, let removed { onRemoval?(removed) }
        return success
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

    static func name(_ title: String) -> String? {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? nil : title
    }
}
