import SwiftUI

struct StudioArtist: View {
    let link: ArtistLink

    var body: some View { StudioArtistPage(link: link).id(link) }
}

private struct StudioArtistPage: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.isActiveTab) private var active
    @State private var page = ArtistPage()
    @State private var lists: [LibraryPlaylist] = []
    @State private var listening: ArtistListening?
    @State private var releases: [ArtistReleaseGroup] = []
    @State private var problem: L10nKey?
    @State private var attempt = 0
    let link: ArtistLink

    init(link: ArtistLink) { self.link = link }

    private var name: String { page.artist?.name ?? Credits.primary(link.name) ?? link.name }

    var body: some View {
        Group {
            if let problem {
                StudioExploreStatus(title: name, problem: problem) { attempt += 1 }
            } else {
                GeometryReader { frame in
                    StudioCollectionView(model(page), loading: page.waitingForSongs,
                                         portraitHeight: ArtistPortrait.clearHeight(in: frame.size.height)) {
                        StudioArtistSections(page: page, name: name, lists: lists, listening: listening, releases: releases)
                    }
                }
            }
        }
        .task(id: active ? attempt : -1) {
            guard active, !page.complete else { return }
            problem = nil
            do {
                let found = try await CatalogLoader.artist(link) { partial in
                    guard !Task.isCancelled, page.loadingPopular else { return }
                    if !page.library.isEmpty && partial.library.isEmpty { return }
                    page = partial
                }
                guard !Task.isCancelled else { return }
                page = found
                releases = ArtistReleaseGroup.grouped(found.releases)
            } catch {
                if !Task.isCancelled { problem = .artistFailed }
            }
        }
        .historyTask(id: active && !page.waitingForSongs ? library.revision : nil) {
            guard active, !page.waitingForSongs else { return }
            let result = try? await LibraryDatabase.shared.artistListening(of: Credits.primary(link.name) ?? link.name)
            if !Task.isCancelled { listening = result }
        }
        .task(id: active && !page.library.isEmpty ? library.revision : nil) {
            guard active, !page.library.isEmpty else { return }
            let matches = await CatalogLoader.playlists(in: library.data.playlists, containing: page.library)
            if !Task.isCancelled { lists = matches }
        }
    }

    private func model(_ page: ArtistPage) -> StudioCollectionData {
        let image = page.portrait.map { Track.picture($0, seed: name) }
        let link = ArtistLink(name: name, deezerID: page.artist?.id ?? self.link.deezerID)
        return StudioCollectionData(
            title: name, description: page.isOffline ? localization[.artistOffline] : "",
            artist: link, picture: image, profile: page,
            tracks: page.playbackTracks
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
        ViewThatFits(in: .horizontal) {
            StudioPill(title: followed ? .following : .follow, selected: followed, action: toggle)
                .fixedSize(horizontal: true, vertical: false)
            StudioButton(symbol: followed ? "checkmark" : "plus", title: followed ? .following : .follow, action: toggle)
        }
        .accessibilityHint(localization[followed ? .unfollowHint : .followHint])
        StudioButton(symbol: "dot.radiowaves.left.and.right", title: .artistRadio) {
            router.open(.studioRadio(.artist(link)))
        }
    }

    private func toggle() {
        Task { await recommendations.toggleSubscription(link.name, id: link.deezerID, cover: cover) }
    }
}

struct StudioArtistHeading: View {
    @EnvironmentObject private var localization: LocalizationManager
    let local: Bool
    let count: Int?
    @Binding var expanded: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(localization[local ? .inLibrary : .popular])
                .font(.headline.weight(.bold)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let count { ArtistDisclosure(count: count, expanded: $expanded) }
        }
        .frame(minHeight: Metrics.touchTarget)
    }
}

extension StudioCollectionSongs {
    /// Keep the full playback order even when only the first few rows are visible.
    func artistPreview() -> StudioCollectionSongs {
        var preview = self
        preview.rows = Array(rows.prefix(5))
        return preview
    }
}

private struct StudioArtistSections: View {
    @EnvironmentObject private var localization: LocalizationManager
    let page: ArtistPage
    let name: String
    let lists: [LibraryPlaylist]
    let listening: ArtistListening?
    let releases: [ArtistReleaseGroup]

    var body: some View {
        if let listening, !listening.isEmpty {
            ArtistListeningSection(listening: listening, studio: true)
        }
        ForEach(releases) { group in
            heading(group.kind.title)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(group.releases, id: \.id) { release in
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
        if !page.library.isEmpty && !page.popular.isEmpty {
            heading(.inLibrary)
            StudioExploreTracks(tracks: page.library)
        }
        if !page.related.isEmpty {
            heading(.relatedArtists)
            StudioExploreArtists(artists: page.related)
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
    }

    private func heading(_ title: L10nKey) -> some View {
        Text(localization[title]).font(.headline.weight(.bold)).padding(.top, 16).accessibilityAddTraits(.isHeader)
    }
}
