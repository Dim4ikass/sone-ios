import SwiftUI

/// A result projection independent of the playback clock. Filter changes reuse the same online response.
struct StudioResults: View {
    private struct Request: Equatable {
        let query: String
        let scope: SearchFilter
        let revision: Int
        let catalog: Int?
        let local: [Track]
        let online: [Track]
    }

    private struct Matches {
        var query = ""
        var albums: [LibraryAlbum] = []
        var artists: [FoundArtist] = []
        var lists: [LibraryPlaylist] = []
        var local = StudioCollectionSongs()
        var online = StudioCollectionSongs()

        var filters: [SearchFilter] {
            var result: [SearchFilter] = [.all]
            if !local.rows.isEmpty || !online.rows.isEmpty { result.append(.tracks) }
            if !artists.isEmpty { result.append(.artists) }
            if !albums.isEmpty { result.append(.albums) }
            if !lists.isEmpty { result.append(.playlists) }
            return result
        }
    }

    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var catalog: StudioCatalog
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var search: SearchStore
    @State private var matches = Matches()
    @State private var answered: Request?
    let active: Bool
    let retry: () -> Void

    var body: some View {
        let filter = search.filter
        let request = Request(query: search.query, scope: filter, revision: library.revision,
                              catalog: catalog.snapshot?.revision, local: filter.site == nil ? search.library : [],
                              online: filter == .library ? [] : search.online.tracks(on: filter.site))
        let valid = matches.query == search.query && answered?.scope == filter
        let filters = matches.filters
        let failures = search.online.failures(on: filter.site)
        LazyVStack(alignment: .leading, spacing: 12) {
            if !PlaylistLink.isLink(search.query) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(filter.choices) { item in
                            StudioPill(title: item.titleKey, selected: filter == item) { search.filter = item }
                        }
                    }
                }
                if filter == .all { ExternalSearchMenu(query: search.query) }
            }
            if valid {
                if filter.showsLibrary { tracks(matches.local, search.approximate ? .similarSpelling : .inLibrary) }
                if filter.shows(.artists) && !matches.artists.isEmpty {
                    section(.artists, count: matches.artists.count)
                    ForEach(filter.visible(matches.artists, of: .artists)) { artist in
                        NavigationLink(value: AppRoute.artist(ArtistLink(name: artist.name))) {
                            StudioRow(title: artist.name, subtitle: localization[.studioArtist]) {
                                ArtCover(art: CoverArt(library.cover(ofSongs: artist.trackIDs) ?? artist.track),
                                         cornerRadius: 0, size: .row).clipShape(Circle())
                            }
                        }
                        .buttonStyle(.pressable)
                    }
                }
                if filter.shows(.albums) && !matches.albums.isEmpty {
                    section(.albums, count: matches.albums.count)
                    ForEach(filter.visible(matches.albums, of: .albums)) { album in
                        NavigationLink(value: AppRoute.album(album)) {
                            StudioRow(title: album.title, subtitle: album.artist) {
                                ArtCover(art: CoverArt(library.cover(ofSongs: album.trackIDs)), cornerRadius: 4, size: .row)
                            }
                        }
                        .buttonStyle(.pressable)
                        .studioHold(album: album)
                    }
                }
                if filter.shows(.playlists) && !matches.lists.isEmpty {
                    section(.playlists, count: matches.lists.count)
                    ForEach(filter.visible(matches.lists, of: .playlists)) { list in
                        NavigationLink(value: AppRoute.playlist(list.id)) {
                            StudioRow(title: list.title, subtitle: localization[.inLibrary]) {
                                StudioPlaylistArt(list: list, radius: 4)
                            }
                        }
                        .buttonStyle(.pressable)
                        .studioHold(list: list)
                    }
                }
                if filter.showsOnline { tracks(matches.online, filter.site == nil ? .searchOnline : filter.titleKey) }
            }
            let empty = filter == .all ? filters.count == 1 : !filters.contains(filter.site != nil || filter == .library ? .tracks : filter)
            if valid && empty && filter != .all && !search.isSearching {
                Button(localization[.studioResetFilters]) { search.filter = .all }
                    .frame(minHeight: 44).foregroundStyle(Studio.green)
            }
            if !valid || (search.isSearching && filter.asksSites) {
                ProgressView().frame(maxWidth: .infinity, minHeight: 44)
            } else if !failures.isEmpty && filter.asksSites {
                let failed = failures.map(\.title).joined(separator: ", ")
                Text(String(format: localization[.searchPartly], failed)).font(.footnote).foregroundStyle(Studio.secondary)
                Button(localization[.tryAgain], action: retry).frame(minHeight: 44)
            } else if empty {
                Text(localization[.searchEmptyTitle]).font(.headline)
                Text(localization[.searchEmptyText]).font(.footnote).foregroundStyle(Studio.secondary)
            }
        }
        .padding(.horizontal, Studio.margin)
        .simultaneousGesture(TapGesture().onEnded { search.remember() })
        .task(id: active ? request : nil) {
            guard active, answered != request else { return }
            let snapshot = library.data, index = catalog.snapshot?.search ?? SearchIndex()
            let task = Task.detached(priority: .userInitiated) { Self.prepare(request, data: snapshot, index: index) }
            let result = await withTaskCancellationHandler(operation: { await task.value }, onCancel: { task.cancel() })
            guard !Task.isCancelled else { return }
            matches = result
            answered = request
        }
    }

    nonisolated private static func prepare(_ request: Request, data: LibrarySnapshot, index: SearchIndex) -> Matches {
        func songs(_ tracks: [Track]) -> StudioCollectionSongs {
            let query = StudioCollectionQuery(revision: request.revision, ids: nil, tracks: tracks, text: "", order: .original)
            return StudioCollectionSongs.prepare(query, list: nil, snapshot: data)
        }
        let query = request.query
        if request.scope.site != nil || request.scope == .library {
            return Matches(query: query, local: songs(request.local), online: songs(request.online))
        }
        let artists = index.artists(query, among: request.local + request.online, namesOnly: request.scope != .artists)
        guard !Task.isCancelled else { return Matches() }
        return Matches(query: query, albums: index.albums(query), artists: artists,
                       lists: SearchIndex.playlists(query, in: data.playlists),
                       local: songs(request.local), online: songs(request.online))
    }

    private func section(_ type: SearchFilter, count: Int) -> some View {
        HStack {
            Text(localization[type.titleKey]).font(.headline.weight(.bold)).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if count > SearchFilter.preview && search.filter == .all {
                showAll(type)
            }
        }
    }

    @ViewBuilder private func tracks(_ songs: StudioCollectionSongs, _ title: L10nKey) -> some View {
        if !songs.rows.isEmpty {
            let preview = search.filter == .all && songs.rows.count > 5
            HStack {
                Text(localization[title]).font(.headline.weight(.bold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if preview { showAll(.tracks) }
            }
            StudioCollectionRows(songs: preview ? first(songs) : songs, chosen: .constant(nil), allowsSelection: false,
                                 onPlay: search.captureSelection())
        }
    }

    private func first(_ songs: StudioCollectionSongs) -> StudioCollectionSongs {
        var result = songs
        result.rows = Array(songs.rows.prefix(5))
        return result
    }

    private func showAll(_ type: SearchFilter) -> some View {
        Button(localization[.showAll]) { search.filter = type }
            .font(.caption.weight(.semibold)).foregroundStyle(Studio.secondary).frame(minHeight: 44)
    }
}
