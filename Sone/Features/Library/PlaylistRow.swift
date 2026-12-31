import SwiftUI

/// A playlist in a list. A swipe to the left deletes it, a long press shows what else can be done.
struct PlaylistRow: View {
    @EnvironmentObject private var downloads: OfflineDownloadManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let list: LibraryPlaylist
    @Binding var dialogs: PlaylistDialogs
    @Binding var folderDialogs: FolderDialogs
    /// Tells in which folder a found playlist lies.
    var showsFolder = false
    var grid = false
    @State private var preview = false

    var body: some View {
        NavigationLink(value: AppRoute.playlist(list.id)) {
            if grid {
                CoverCard(art: library.art(of: list), title: list.title, subtitle: subtitle, width: nil)
            } else {
                CatalogRow(art: library.art(of: list), title: list.title, subtitle: subtitle)
            }
        }
        .buttonStyle(.pressable)
        .contextMenu {
            Button { preview = true } label: { Label(localization[.coverPreview], systemImage: "photo") }
            PinButton(pin: Pin(list))
            StartPinButton(.playlist(list.id))
            Button { dialogs.rename(list) } label: { Label(localization[.rename], systemImage: "pencil") }
            moving
            Button { downloads.download(missing) } label: {
                Label(localization[.downloadPlaylist], systemImage: "arrow.down.circle")
            }
            Button(role: .destructive) { dialogs.delete(list) } label: {
                Label(localization[.deletePlaylist], systemImage: "trash")
            }
        }
        .fullScreenCover(isPresented: $preview) { ArtworkPreview(art: library.art(of: list), title: list.title) }
        .rowSwipe(left: RowAction(title: localization[.delete], symbolName: "trash", color: .red, isDestructive: true) {
            dialogs.delete(list)
        })
    }

    private var subtitle: String {
        let count = String(format: localization[.trackCount], list.entries.count)
        guard showsFolder, let folder = list.folderID.flatMap(library.folder) else { return count }
        return "\(folder.title) · \(count)"
    }

    @ViewBuilder
    private var moving: some View {
        Menu {
            ForEach(library.data.folders.filter { $0.id != list.folderID }) { folder in
                Button { move(to: folder.id) } label: { Label(folder.title, systemImage: "folder") }
            }
            Button { folderDialogs.create(with: list) } label: {
                Label(localization[.newFolder], systemImage: "folder.badge.plus")
            }
        } label: {
            Label(localization[.moveToFolder], systemImage: "folder")
        }
        if list.folderID != nil {
            Button { move(to: nil) } label: {
                Label(localization[.removeFromFolder], systemImage: "folder.badge.minus")
            }
        }
    }

    private func move(to folder: String?) {
        Task { await library.movePlaylist(list.id, toFolder: folder) }
    }

    /// Songs that are not on the device yet.
    private var missing: [Track] {
        let stored = Set(library.data.downloads)
        return library.queue(list.entries.map(\.trackID)).filter { $0.site != nil && !stored.contains($0.id) }
    }
}
