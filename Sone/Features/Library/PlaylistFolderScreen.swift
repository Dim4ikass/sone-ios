import SwiftUI

/// The playlists of one folder.
struct PlaylistFolderScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss

    let id: String

    @State private var dialogs = PlaylistDialogs()
    @State private var folderDialogs = FolderDialogs()

    var body: some View {
        let folder = library.folder(id)
        let lists = library.playlists(in: id)
        ScreenScaffold(title: folder?.title ?? localization[.playlists]) {
            if lists.isEmpty {
                EmptyStateView(symbolName: "folder", title: localization[.emptyList], text: localization[.folderEmpty])
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(lists) { list in
                        PlaylistRow(list: list, dialogs: $dialogs, folderDialogs: $folderDialogs)
                    }
                }
                .listCard()
            }
        }
        .animation(Motion.smooth, value: lists.map(\.id))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let folder {
                    Menu {
                        FolderActions(folder: folder, dialogs: $folderDialogs)
                    } label: {
                        Image(systemName: "ellipsis")
                            .frame(width: 32, height: Metrics.touchTarget)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(localization[.more])
                }
            }
        }
        .playlistDialogs($dialogs)
        .folderDialogs($folderDialogs) { dismiss() }
    }
}

/// What can be done with a folder, for menus.
struct FolderActions: View {
    @EnvironmentObject private var localization: LocalizationManager

    let folder: PlaylistFolder
    @Binding var dialogs: FolderDialogs

    var body: some View {
        Button { dialogs.rename(folder) } label: { Label(localization[.rename], systemImage: "pencil") }
        Button(role: .destructive) { dialogs.delete(folder) } label: {
            Label(localization[.deleteFolder], systemImage: "trash")
        }
    }
}

/// A folder in the list of playlists.
struct FolderRow: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let folder: PlaylistFolder
    @Binding var dialogs: FolderDialogs

    var body: some View {
        NavigationLink(value: AppRoute.folder(folder.id)) {
            HStack(spacing: Metrics.gap) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 56, height: 56)
                    .insetSurface(in: RoundedRectangle(cornerRadius: Metrics.rowRadius, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(folder.title).font(.body.weight(.medium))
                    Text(String(format: localization[.playlistCount], library.playlists(in: folder.id).count))
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: Metrics.gap)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .contextMenu { FolderActions(folder: folder, dialogs: $dialogs) }
    }
}
