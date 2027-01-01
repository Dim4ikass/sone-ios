import SwiftUI

/// What was found, as far as the chosen filter shows it.
struct SearchResults: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var search: SearchStore

    let onRetry: () -> Void

    /// The query whose songs of the library are all shown.
    @State private var expandedQuery: String?

    init(onRetry: @escaping () -> Void) {
        self.onRetry = onRetry
    }

    /// More library songs than this would push the online ones out of sight.
    private static let libraryPreview = 5

    var body: some View {
        let filter = search.filter
        let artists = !filter.shows(.artists) ? [] : search.index.artists(
            search.query, among: search.library + search.online.all, namesOnly: filter == .all
        )
        let albums = filter.shows(.albums) ? search.index.albums(search.query) : []
        let playlists = filter.shows(.playlists) ? SearchIndex.playlists(search.query, in: library.data.playlists) : []
        let online = filter.showsOnline ? search.online.tracks(on: filter.site) : []
        let hasTracks = (filter.showsLibrary && !search.library.isEmpty) || !online.isEmpty

        VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
            if filter.showsLibrary { libraryTracks(showsAll: filter != .all) }
            part(.artists, artists) { artist in
                NavigationLink(value: AppRoute.artist(ArtistLink(name: artist.name))) {
                    CatalogRow(
                        art: CoverArt(library.cover(ofSongs: artist.trackIDs) ?? artist.track), title: artist.name,
                        subtitle: artist.trackIDs.isEmpty ? localization[.searchOnline] : count(artist.trackIDs.count),
                        isRound: true
                    )
                }
            }
            part(.albums, albums) { album in
                NavigationLink(value: AppRoute.album(album)) {
                    CatalogRow(
                        art: CoverArt(library.cover(ofSongs: album.trackIDs)), title: album.title,
                        subtitle: album.artist.isEmpty ? count(album.trackIDs.count) : album.artist
                    )
                }
            }
            part(.playlists, playlists) { list in
                NavigationLink(value: AppRoute.playlist(list.id)) {
                    CatalogRow(art: library.art(of: list), title: list.title, subtitle: count(list.entries.count))
                }
            }
            if !online.isEmpty {
                SectionView(localization[filter.site == nil ? .searchOnline : filter.titleKey]) {
                    TrackList(tracks: online, queue: online, allowsSwipes: true,
                              onPlay: search.captureSelection())
                }
            }
            status(filter, isEmpty: !hasTracks && artists.isEmpty && albums.isEmpty && playlists.isEmpty)
        }
        // Whoever opens something has found what the query was for.
        .simultaneousGesture(TapGesture().onEnded { search.remember() })
        .task(id: library.data.items.count) { await search.loadIndex() }
    }

    @ViewBuilder
    private func libraryTracks(showsAll: Bool) -> some View {
        if !search.library.isEmpty {
            let isExpanded = showsAll || expandedQuery == search.query
            SectionView(localization[search.approximate ? .similarSpelling : .inLibrary]) {
                TrackList(
                    tracks: isExpanded ? search.library : Array(search.library.prefix(Self.libraryPreview)),
                    queue: search.library, allowsSwipes: true, onPlay: search.captureSelection()
                )
                if !isExpanded, search.library.count > Self.libraryPreview {
                    Button(localization[.showAll]) {
                        withAnimation(Motion.smooth) { expandedQuery = search.query }
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: Metrics.touchTarget)
                }
            }
        }
    }

    /// Artists, albums or playlists. Among everything else only the first ones, with the way to the others.
    @ViewBuilder
    private func part<Item: Identifiable, Row: View>(
        _ part: SearchFilter, _ items: [Item], @ViewBuilder row: @escaping (Item) -> Row
    ) -> some View {
        let shown = search.filter.visible(items, of: part)
        if !shown.isEmpty {
            SectionView(localization[part.titleKey]) {
                LazyVStack(spacing: 0) {
                    ForEach(shown) { item in row(item).buttonStyle(.pressable) }
                }
                .listCard()
                if shown.count < items.count {
                    Button(localization[.showAll]) {
                        withAnimation(Motion.snappy) { search.filter = part }
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: Metrics.touchTarget)
                }
            }
        }
    }

    private func count(_ songs: Int) -> String { String(format: localization[.trackCount], songs) }

    @ViewBuilder
    private func status(_ filter: SearchFilter, isEmpty: Bool) -> some View {
        let failed = search.online.failures(on: filter.site).map(\.title).joined(separator: ", ")
        if !filter.asksSites {
            if isEmpty { NothingFound() }
        } else if search.isSearching, isEmpty {
            LoadingRows()
        } else if search.isSearching {
            HStack(spacing: Metrics.gap) {
                ProgressView()
                Text(localization[.searchRunning]).font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        } else if !failed.isEmpty, isEmpty {
            EmptyStateView(
                symbolName: "wifi.slash",
                title: String(format: localization[.searchPartly], failed),
                text: localization[.checkConnection],
                retry: onRetry
            )
        } else if !failed.isEmpty {
            Text(String(format: localization[.searchPartly], failed))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        } else if isEmpty {
            NothingFound()
        }
    }
}
