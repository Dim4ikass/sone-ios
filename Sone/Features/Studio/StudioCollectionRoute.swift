import SwiftUI

struct StudioCollectionRoute: View {
    let route: AppRoute

    @ViewBuilder var body: some View {
        switch route {
        case .playlist, .album, .mix, .smartPlaylist:
            StudioLocalCollection(route: route)
        case .folder(let id): StudioExplorePlaylists(folderID: id)
        case .category(let category): StudioExploreLibrary(category: category)
        case .artist(let link): StudioArtist(link: link)
        case .release, .onlinePlaylist: StudioRemoteCollection(route: route)
        case .explore(let topic): StudioExplore(topic: topic)
        case .genre(let genre): StudioExploreGenre(genre: genre)
        case .studioStation(let station): StudioExploreStation(station: station).id(station.logo)
        case .studioRadio(let seed): StudioSeedPage(seed: seed)
        case .settings, .stats, .updates, .recents:
            StudioProfileDestination(route: route)
        default: RouteView(route: route)
        }
    }
}

private struct StudioLocalCollection: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @Environment(\.isActiveTab) private var active
    let route: AppRoute

    @ViewBuilder var body: some View {
        switch route {
        case .playlist(let id):
            if let list = library.playlist(id) {
                StudioCollectionView(StudioCollectionData(
                    title: list.title, description: list.note, picture: library.cover(of: list.entries),
                    list: list, pin: Pin(list), ids: list.entries.map(\.trackID)
                )) {
                    if active {
                        // Keep catalog requests behind the visible end of the user's collection.
                        LazyVStack(alignment: .leading, spacing: 0) {
                            PlaylistSuggestionsSection(
                                playlistID: list.id, playlistTitle: list.title, hasTracks: !list.entries.isEmpty
                            )
                        }
                    }
                }
            } else {
                StudioExplorePage(title: localization[.playlists]) {
                    Text(localization[.unavailable]).foregroundStyle(Studio.secondary)
                }
            }
        case .album(let album):
            StudioCollectionView(StudioCollectionData(
                title: album.title, artist: album.artist.isEmpty ? nil : ArtistLink(name: album.artist),
                picture: library.picture(of: album), pin: Pin(album), album: album, ids: album.trackIDs
            ))
            .recordsHomeResume(of: album)
        case .smartPlaylist(let list):
            let ids = library.smartPlaylists[list]
            Group {
                if let ids {
                    StudioCollectionView(StudioCollectionData(
                        title: localization[list.titleKey], description: localization[list.hintKey],
                        picture: library.cover(ofSongs: ids), smart: list, ids: ids
                    ))
                } else {
                    StudioExplorePage(title: localization[list.titleKey]) { ProgressView() }
                }
            }
            .loadsSmartPlaylists()
        case .mix(let kind):
            let mix = recommendations.mixes.first { $0.kind == kind }
            let tracks = mix?.tracks ?? []
            StudioCollectionView(StudioCollectionData(
                title: kind.displayName(localization, in: recommendations.mixes),
                description: tracks.isEmpty ? localization[.mixHint] : credits(tracks),
                picture: tracks.first, isMix: true, tracks: tracks
            )) {
                if let mix { MixExplanation(mix: mix) }
                NavigationLink(value: AppRoute.dislikes) {
                    Label(localization[.dislikes], systemImage: "minus.circle").frame(minHeight: 44)
                }
                .buttonStyle(.pressable)
            }
        default: EmptyView()
        }
    }

    private func credits(_ tracks: [Track]) -> String {
        var result: [String] = []
        for track in tracks {
            if let artist = track.artist.flatMap(Credits.primary), !result.contains(artist) { result.append(artist) }
            if result.count == 3 { break }
        }
        return result.joined(separator: ", ")
    }
}

private struct StudioRemoteCollection: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var explore: ExploreService
    @EnvironmentObject private var recommendations: RecommendationStore
    @Environment(\.isActiveTab) private var active
    @State private var songs: [Track]?
    @State private var problem: L10nKey?
    @State private var attempt = 0
    let route: AppRoute

    private var model: StudioCollectionData {
        let tracks = songs ?? []
        switch route {
        case .release(let release, let artist):
            return StudioCollectionData(
                title: release.title, description: localization.details(of: release), artist: ArtistLink(name: artist),
                picture: .picture(release.cover, seed: release.title),
                album: LibraryAlbum(release: release, artist: artist), tracks: tracks
            )
        case .onlinePlaylist(let list):
            return StudioCollectionData(
                title: list.title, description: list.author ?? "", picture: .picture(list.cover, seed: list.title),
                remote: list, tracks: tracks
            )
        default: return StudioCollectionData(title: "")
        }
    }

    var body: some View {
        Group {
            if songs != nil { StudioCollectionView(model) }
            else { StudioExploreStatus(title: model.title, problem: problem) { attempt += 1 } }
        }
        .task(id: active ? attempt : -1) {
            guard active, songs == nil else { return }
            problem = nil
            do {
                let tracks: [Track]
                switch route {
                case .onlinePlaylist(let list):
                    tracks = try await explore.tracks(of: list)
                case .release(let release, _):
                    if let item = recommendations.releases.first(where: { $0.id == release.id }) {
                        await recommendations.markRead(item)
                    }
                    tracks = try await CatalogLoader.tracks(of: release)
                default: return
                }
                if !Task.isCancelled { songs = tracks }
            } catch {
                if !Task.isCancelled { problem = ExploreService.message(for: error) }
            }
        }
    }
}

/// A single scrolling region for lists, loading states and retry controls.
struct StudioExplorePage<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        StudioScroll(placement: .navigation) {
            HStack(spacing: 4) {
                StudioButton(symbol: "chevron.left", title: .back) { dismiss() }
                    .background(Studio.surface, in: Circle())
                Text(title).font(.title2.weight(.bold)).lineLimit(2).accessibilityAddTraits(.isHeader)
                    .scrollingTitle()
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
        } content: {
            VStack(alignment: .leading, spacing: 16) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Studio.margin).padding(.top, 12).padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.immediately)
        .background { Studio.background.ignoresSafeArea() }
    }
}

struct StudioExploreStatus: View {
    @EnvironmentObject private var localization: LocalizationManager
    let title: String
    let problem: L10nKey?
    let retry: () -> Void

    var body: some View {
        StudioExplorePage(title: title) {
            if let problem {
                Text(localization[problem]).foregroundStyle(Studio.secondary)
                Button(localization[.tryAgain], action: retry).frame(minHeight: 44)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 88)
            }
        }
    }
}
