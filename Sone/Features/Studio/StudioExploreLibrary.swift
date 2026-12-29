import SwiftUI

struct StudioExploreLibrary: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var sync: SyncService
    let category: LibraryCategory

    @ViewBuilder var body: some View {
        switch category {
        case .favorites:
            StudioCollectionView(StudioCollectionData(
                title: localization[.favorites], picture: library.cover(ofSongs: library.data.favorites),
                favorites: true, ids: library.data.favorites
            ))
            .onAppear { sync.pull() }
        case .songs:
            StudioCollectionView(StudioCollectionData(
                title: localization[.categorySongs], picture: library.tracks.first, ids: library.tracks.map(\.id)
            ))
        case .downloaded:
            let ids = library.data.downloads + library.tracks.lazy.filter { $0.site == nil }.map(\.id)
            StudioCollectionView(StudioCollectionData(
                title: localization[.categoryDownloaded], description: ids.isEmpty ? localization[.downloadedHint] : "",
                picture: library.cover(ofSongs: ids), ids: ids
            ))
        case .artists, .albums: StudioExploreCatalog(category: category)
        case .playlists: StudioExplorePlaylists(folderID: nil)
        case .radio: StudioExploreRadio()
        }
    }
}

private struct StudioExploreCatalog: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var pins: PinStore
    @EnvironmentObject private var catalog: StudioCatalog
    @EnvironmentObject private var recommendations: RecommendationStore
    @Environment(\.visualsPaused) private var paused
    @Environment(\.scenePhase) private var phase
    @State private var text = ""
    @State private var page: StudioLibraryEntry.Page?
    @State private var answered: StudioLibraryEntry.Request?
    let category: LibraryCategory

    var body: some View {
        let active = !paused && phase == .active
        let request = StudioLibraryEntry.Request(
            revision: library.revision, catalog: catalog.snapshot?.revision, filter: category,
            query: text, reversed: false, pins: pins.pins, subscriptions: recommendations.subscriptions, language: localization.language
        )
        return StudioExplorePage(title: localization[category.titleKey]) {
            StudioField(text: $text, prompt: .filterPrompt)
            if let page {
                if page.entries.isEmpty {
                    let hint: L10nKey = category == .artists ? .emptyArtistsHint : .emptyAlbumsHint
                    Text(localization[text.isEmpty ? hint : .searchEmptyTitle]).foregroundStyle(Studio.secondary)
                }
                LazyVStack(spacing: 0) {
                    ForEach(page.entries) { item in
                        StudioLibraryRow(
                            entry: item, queue: [], grid: false,
                            pinned: item.pin.map { pins.contains($0) } ?? false
                        )
                    }
                }
            } else if catalog.failed {
                Button(localization[.tryAgain]) { Task { await catalog.load(library.revision, likes: library.data.likedAlbums) } }
            } else {
                ProgressView()
            }
        }
        .task(id: active ? library.revision : nil) {
            if active { await catalog.load(library.revision, likes: library.data.likedAlbums) }
        }
        .task(id: active ? request : nil) {
            guard active, answered != request, let snapshot = catalog.snapshot else { return }
            if !request.query.isEmpty { try? await Task.sleep(for: .milliseconds(90)) }
            guard !Task.isCancelled else { return }
            let result = await StudioLibraryEntry.load(request, data: library.data, catalog: snapshot)
            guard !Task.isCancelled else { return }
            page = result
            answered = request
        }
    }
}

struct StudioExplorePlaylists: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var folders = FolderDialogs()
    let folderID: String?

    var body: some View {
        let folder = folderID.flatMap { library.folder($0) }
        let lists = library.playlists(in: folderID).filter { matches($0.title) }
        let groups = library.data.folders.filter { matches($0.title) }
        return StudioExplorePage(title: folder?.title ?? localization[.playlists]) {
            HStack(spacing: 4) {
                StudioField(text: $text, prompt: .filterPrompt)
                if let folder {
                    Menu {
                        FolderActions(folder: folder, dialogs: $folders)
                    } label: { StudioIcon(symbol: "ellipsis").frame(width: 44, height: 44) }
                    .accessibilityLabel(localization[.more])
                } else {
                    StudioButton(symbol: "folder.badge.plus", title: .newFolder) { folders.create() }
                    StudioButton(symbol: "plus", title: .createPlaylist) { router.quickAdd = .create }
                }
            }
            if lists.isEmpty && (folderID != nil || groups.isEmpty) {
                Text(localization[text.isEmpty ? .emptyList : .searchEmptyTitle]).foregroundStyle(Studio.secondary)
                if !text.isEmpty {
                    Button(localization[.clearSearch]) { text = "" }.frame(minHeight: 44)
                } else if folderID == nil {
                    Button(localization[.importMusic]) { router.quickAdd = .load }.frame(minHeight: 44)
                }
            }
            LazyVStack(spacing: 0) {
                if folderID == nil {
                    ForEach(groups) { folder in
                        NavigationLink(value: AppRoute.folder(folder.id)) {
                            StudioRow(title: folder.title, subtitle: localization[.studioFolder]) {
                                ZStack { Studio.surface; StudioIcon(symbol: "folder.fill") }
                            }
                        }
                        .buttonStyle(.pressable)
                        .contextMenu { FolderActions(folder: folder, dialogs: $folders) }
                    }
                }
                ForEach(lists) { list in
                    HStack(spacing: 4) {
                        NavigationLink(value: AppRoute.playlist(list.id)) {
                            StudioRow(title: list.title, subtitle: String(format: localization[.trackCount], list.entries.count)) {
                                StudioPlaylistArt(list: list, radius: Studio.radius)
                            }
                        }
                        .buttonStyle(.pressable)
                        .studioHold(list: list)
                        StudioListMenuButton(list: list)
                    }
                }
            }
        }
        .folderDialogs($folders) { if folderID != nil { dismiss() } }
    }

    private func matches(_ name: String) -> Bool {
        text.isEmpty || SongText.words(text).allSatisfy(SongText.fold(name).contains)
    }

}
