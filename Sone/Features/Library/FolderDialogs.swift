import SwiftUI

/// The questions before a folder is made, gets another name or is deleted.
struct FolderDialogs {
    /// Both stay after the answer, so that the text does not change while the dialog fades out.
    fileprivate var folder: PlaylistFolder?
    /// Goes into the new folder.
    fileprivate var playlistID: String?
    fileprivate var name = ""
    fileprivate var isCreating = false
    fileprivate var isRenaming = false
    fileprivate var isDeleting = false

    init() {}

    mutating func create(with list: LibraryPlaylist? = nil) {
        playlistID = list?.id
        name = ""
        isCreating = true
    }

    mutating func rename(_ folder: PlaylistFolder) {
        self.folder = folder
        name = folder.title
        isRenaming = true
    }

    mutating func delete(_ folder: PlaylistFolder) {
        self.folder = folder
        isDeleting = true
    }
}

private struct FolderDialogsModifier: ViewModifier {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @Binding var dialogs: FolderDialogs
    let onDelete: () -> Void

    func body(content: Content) -> some View {
        let folder = dialogs.folder
        content
            .alert(localization[.newFolder], isPresented: $dialogs.isCreating) {
                TextField(localization[.folderName], text: $dialogs.name)
                Button(localization[.cancel], role: .cancel) {}
                Button(localization[.create]) {
                    let (name, playlist) = (dialogs.name, dialogs.playlistID)
                    Task { await library.createFolder(name, with: playlist) }
                }
            }
            .alert(localization[.rename], isPresented: $dialogs.isRenaming) {
                TextField(localization[.folderName], text: $dialogs.name)
                Button(localization[.cancel], role: .cancel) {}
                Button(localization[.save]) {
                    guard let folder else { return }
                    let name = dialogs.name
                    Task { await library.renameFolder(folder.id, to: name) }
                }
            }
            .alert(
                String(format: localization[.deleteFolderQuestion], folder?.title ?? ""),
                isPresented: $dialogs.isDeleting
            ) {
                Button(localization[.cancel], role: .cancel) {}
                Button(localization[.delete], role: .destructive) {
                    guard let folder else { return }
                    onDelete()
                    Task { await library.deleteFolder(folder.id) }
                }
            } message: {
                Text(localization[.deleteFolderText])
            }
    }
}

extension View {
    /// - Parameter onDelete: Leaves the screen of a folder before it is gone.
    func folderDialogs(_ dialogs: Binding<FolderDialogs>, onDelete: @escaping () -> Void = {}) -> some View {
        modifier(FolderDialogsModifier(dialogs: dialogs, onDelete: onDelete))
    }
}
