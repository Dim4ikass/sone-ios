import Foundation

/// Folders of playlists, and playlists that are computed.
extension LibraryStore {
    func folder(_ id: String) -> PlaylistFolder? { data.folders.first { $0.id == id } }

    /// - Parameter folder: Nil stands for the root.
    func playlists(in folder: String?) -> [LibraryPlaylist] { data.playlists.filter { $0.folderID == folder } }

    /// - Parameter playlist: Moves into the new folder right away.
    func createFolder(_ title: String, with playlist: String? = nil) async {
        guard let title = Self.name(title) else { return }
        await change { db in
            let folder = try await db.createFolder(title)
            if let playlist { try await db.movePlaylist(playlist, toFolder: folder) }
        }
    }

    func renameFolder(_ id: String, to title: String) async {
        guard let title = Self.name(title) else { return }
        await change { try await $0.renameFolder(id, to: title) }
    }

    /// The playlists in it stay and go back to the root.
    func deleteFolder(_ id: String) async {
        await change { try await $0.deleteFolder(id) }
    }

    /// - Parameter folder: Nil takes the playlist out of its folder.
    func movePlaylist(_ id: String, toFolder folder: String?) async {
        await change { try await $0.movePlaylist(id, toFolder: folder) }
    }

    // MARK: - Smart playlists

    /// Cheap enough to be asked whenever something was played or added. The old lists stay if that fails.
    func loadSmartPlaylists() async {
        var lists: [SmartPlaylist: [String]] = [:]
        for list in SmartPlaylist.allCases {
            guard let ids = try? await db.songs(of: list) else { return }
            lists[list] = ids
        }
        if !Task.isCancelled, lists != smartPlaylists { smartPlaylists = lists }
    }
}
