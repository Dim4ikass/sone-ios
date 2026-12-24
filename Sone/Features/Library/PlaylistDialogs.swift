import SwiftUI

/// The questions before a playlist gets another name or is deleted.
struct PlaylistDialogs {
    /// Stays after the answer, so that the text does not change while the dialog fades out.
    fileprivate var list: LibraryPlaylist?
    fileprivate var name = ""
    fileprivate var isRenaming = false
    fileprivate var isDeleting = false

    init() {}

    mutating func rename(_ list: LibraryPlaylist) {
        self.list = list
        name = list.title
        isRenaming = true
    }

    mutating func delete(_ list: LibraryPlaylist) {
        self.list = list
        isDeleting = true
    }
}

private struct PlaylistDialogsModifier: ViewModifier {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @Binding var dialogs: PlaylistDialogs
    let onDelete: () -> Void

    func body(content: Content) -> some View {
        let list = dialogs.list
        content
            .alert(localization[.rename], isPresented: $dialogs.isRenaming) {
                TextField(localization[.playlistName], text: $dialogs.name)
                Button(localization[.cancel], role: .cancel) {}
                Button(localization[.save]) {
                    guard let list else { return }
                    let name = dialogs.name
                    Task { await library.renamePlaylist(list.id, to: name) }
                }
            }
            .alert(
                String(format: localization[.deletePlaylistQuestion], list?.title ?? ""),
                isPresented: $dialogs.isDeleting
            ) {
                Button(localization[.cancel], role: .cancel) {}
                Button(localization[.delete], role: .destructive) {
                    guard let list else { return }
                    onDelete()
                    Task { await library.deletePlaylist(list.id) }
                }
            } message: {
                Text(localization[.deletePlaylistText])
            }
    }
}

extension View {
    /// - Parameter onDelete: Leaves the screen of a playlist before it is gone.
    func playlistDialogs(_ dialogs: Binding<PlaylistDialogs>, onDelete: @escaping () -> Void = {}) -> some View {
        modifier(PlaylistDialogsModifier(dialogs: dialogs, onDelete: onDelete))
    }
}
