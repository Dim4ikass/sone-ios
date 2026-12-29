import SwiftUI

struct StudioArtist: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.isActiveTab) private var active
    @State private var page: ArtistPage?
    @State private var lists: [LibraryPlaylist] = []
    @State private var problem: L10nKey?
    @State private var attempt = 0
    let link: ArtistLink

    private var name: String { page?.artist?.name ?? Credits.primary(link.name) ?? link.name }

    var body: some View {
        Group {
            if let page {
                StudioCollectionView(model(page)) {
                    StudioArtistSections(page: page, name: name, lists: lists)
                }
            } else {
                StudioExploreStatus(title: name, problem: problem) { attempt += 1 }
            }
        }
        .task(id: active ? attempt : -1) {
            guard active, page == nil else { return }
            problem = nil
            do {
                let found = try await CatalogLoader.artist(link)
                guard !Task.isCancelled else { return }
                page = found
                lists = await CatalogLoader.playlists(in: library.data.playlists, containing: found.library)
            } catch {
                if !Task.isCancelled { problem = .artistFailed }
            }
        }
    }

    private func model(_ page: ArtistPage) -> StudioCollectionData {
        let tracks = page.popular.isEmpty ? page.library : page.popular
        let image = page.artist?.photo.map { Track.picture($0, seed: name) } ?? tracks.first
        let link = ArtistLink(name: name, deezerID: page.artist?.id ?? self.link.deezerID)
        return StudioCollectionData(
            title: name, description: page.isOffline ? localization[.artistOffline] : "",
            artist: link, picture: image, artistPage: true, localArtist: page.popular.isEmpty, tracks: tracks
        )
    }
}

struct StudioArtistActions: View {
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    let link: ArtistLink
    let cover: String?

    var body: some View {
        let followed = recommendations.isFollowed(link.name, id: link.deezerID)
        StudioPill(title: followed ? .following : .follow, selected: followed) {
            Task { await recommendations.toggleSubscription(link.name, id: link.deezerID, cover: cover) }
        }
        .accessibilityHint(localization[followed ? .unfollowHint : .followHint])
        StudioButton(symbol: "dot.radiowaves.left.and.right", title: .artistRadio) {
            router.open(.studioRadio(.artist(link)))
        }
    }
}

private struct StudioArtistSections: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.isActiveTab) private var active
    let page: ArtistPage
    let name: String
    let lists: [LibraryPlaylist]

    var body: some View {
        if !page.releases.isEmpty {
            heading(.releases)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(page.releases, id: \.id) { release in
                        NavigationLink(value: AppRoute.release(release, artist: name)) {
                            VStack(alignment: .leading, spacing: 6) {
                                StudioCover(track: .picture(release.cover, seed: release.title), size: .card)
                                    .frame(width: 149, height: 149)
                                Text(release.title).font(.subheadline.weight(.semibold))
                                Text(localization.details(of: release)).font(.caption).foregroundStyle(Studio.secondary)
                            }
                            .frame(width: 149, alignment: .leading)
                            .lineLimit(2).multilineTextAlignment(.leading)
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
        }
        if !page.related.isEmpty {
            heading(.relatedArtists)
            StudioExploreArtists(artists: page.related)
        }
        if !page.library.isEmpty && !page.popular.isEmpty {
            heading(.inLibrary)
            StudioExploreTracks(tracks: page.library)
        }
        if !lists.isEmpty {
            heading(.playlists)
            LazyVStack(spacing: 0) {
                ForEach(lists) { list in
                    NavigationLink(value: AppRoute.playlist(list.id)) {
                        StudioRow(title: list.title, subtitle: String(format: localization[.trackCount], list.entries.count)) {
                            StudioPlaylistArt(list: list, radius: Studio.radius)
                        }
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
        if active, let artist = page.artist, !page.isOffline {
            // Only a resolved catalog artist can be looked up, and only at the end of the page.
            LazyVStack(alignment: .leading, spacing: 0) { ArtistBiography(artist: artist) }
        }
    }

    private func heading(_ title: L10nKey) -> some View {
        Text(localization[title]).font(.headline.weight(.bold)).padding(.top, 16).accessibilityAddTraits(.isHeader)
    }
}
