import SwiftUI

/// Popular songs, releases from new to old and similar artists. The songs of the library are shown
/// without the network too.
struct ArtistScreen: View {
    let link: ArtistLink

    var body: some View { ArtistPageContent(link: link).id(link) }
}

private struct ArtistPageContent: View {
    @EnvironmentObject private var portraitAppearance: AppearanceStore
    @Environment(\.colorScheme) private var portraitScheme
    private var profileColor: Color {
        let dark = portraitScheme == .dark
        let scene = portraitAppearance.resolvedWallpaper.scene(isDark: dark)
        return (scene?.base ?? Wallpaper.plainColor(isDark: dark)).color
    }
    @Environment(\.engine) private var audio
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var toasts: ToastCenter
    @EnvironmentObject private var library: LibraryStore

    let link: ArtistLink

    @State private var page: ArtistPage?
    @State private var hasFailed = false
    @State private var attempt = 0
    @State private var isStartingRadio = false
    @State private var allPopular = false
    @State private var allLocal = false
    @State private var releaseGroups: [ArtistReleaseGroup] = []
    @State private var listening: ArtistListening?
    /// Kept, not observed here, see `ArtistScroll`.
    @State private var scroll = ArtistScroll()

    private struct Request: Equatable {
        let link: ArtistLink
        let attempt: Int
    }

    init(link: ArtistLink) {
        self.link = link
    }

    private var name: String { page?.artist?.name ?? Credits.primary(link.name) ?? link.name }
    private var deezerID: Int64? { page?.artist?.id ?? link.deezerID }

    var body: some View {
        GeometryReader { frame in
            let height = ArtistPortrait.clearHeight(in: frame.size.height)
            ScreenScaffold(title: "", solidBackground: profileColor) {
                VStack(alignment: .leading, spacing: Metrics.gap) {
                    ArtistPortrait(name: name, page: page, height: height, scroll: scroll)
                        .padding(.horizontal, -Metrics.margin)
                        .padding(.top, -Metrics.gap)
                    actions
                    if page?.artist != nil || page?.complete == true {
                        ArtistBiography(artist: page?.artist, name: name)
                    }
                }
                sections
            }
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                // Beyond the portrait nothing changes any more. Below zero the page is pulled down.
                let distance = (geometry.contentOffset.y + geometry.contentInsets.top).rounded()
                return max(-height, min(height, distance))
            } action: { _, distance in
                scroll.show(distance)
            }
        }
        .task(id: Request(link: link, attempt: attempt)) {
            guard page?.complete != true else { return }
            hasFailed = false
            do {
                let result = try await CatalogLoader.artist(link) { partial in
                    guard !Task.isCancelled, page?.loadingPopular != false else { return }
                    if page?.library.isEmpty == false && partial.library.isEmpty { return }
                    page = partial
                }
                if !Task.isCancelled {
                    releaseGroups = ArtistReleaseGroup.grouped(result.releases)
                    page = result
                }
            } catch { if !Task.isCancelled { hasFailed = true } }
        }
        // The revision of the library changes with likes, the history with every play.
        .historyTask(id: page?.waitingForSongs == false ? library.revision : nil) {
            guard page?.waitingForSongs == false else { return }
            // The same name as for the songs of the library, so it works without the network too.
            let result = try? await LibraryDatabase.shared.artistListening(of: Credits.primary(link.name) ?? link.name)
            if !Task.isCancelled, let result { listening = result }
        }
    }

    @ViewBuilder
    private var sections: some View {
        if hasFailed {
            EmptyStateView(
                symbolName: "exclamationmark.triangle",
                title: localization[.artistFailed],
                text: localization[.checkConnection],
                retry: { attempt += 1 }
            )
        } else {
            content(page ?? ArtistPage())
        }
    }

    private var actions: some View {
        let isFollowed = recommendations.isFollowed(name, id: deezerID)
        let queue = page?.playbackTracks
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                playButton(queue)
                followButton(isFollowed: isFollowed, isNamed: true)
                radioButton(isNamed: true)
            }
            .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    playButton(queue)
                    followButton(isFollowed: isFollowed, isNamed: true)
                }
                radioButton(isNamed: true)
            }
            .fixedSize(horizontal: true, vertical: false)
            HStack(spacing: Metrics.gap) {
                playButton(queue)
                followButton(isFollowed: isFollowed, isNamed: false)
                radioButton(isNamed: false)
            }
        }
    }

    private func playButton(_ queue: [Track]?) -> some View {
        RoundGlassButton(symbolName: "play.fill", title: localization[.play]) {
            if let queue, let first = queue.first { audio?.play(first, in: queue) }
        }
        .disabled(queue?.first == nil)
    }

    @ViewBuilder
    private func followButton(isFollowed: Bool, isNamed: Bool) -> some View {
        let title = localization[isFollowed ? .following : .follow]
        let symbolName = isFollowed ? "checkmark" : "plus"
        let hint = localization[isFollowed ? .unfollowHint : .followHint]
        if isNamed {
            AccentButton(title: title, symbolName: symbolName) { toggleFollow() }
                .accessibilityHint(hint)
        } else {
            RoundGlassButton(symbolName: symbolName, title: title) { toggleFollow() }
                .accessibilityHint(hint)
        }
    }

    private func toggleFollow() {
        Task {
            await recommendations.toggleSubscription(name, id: deezerID, cover: page?.portrait)
        }
    }

    private func radioButton(isNamed: Bool) -> some View {
        Button(action: startRadio) {
            HStack(spacing: 6) {
                if isStartingRadio {
                    ProgressView()
                } else {
                    Image(systemName: "dot.radiowaves.left.and.right")
                }
                if isNamed { Text(localization[.artistRadio]).lineLimit(1) }
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, isNamed ? 16 : 0)
            .frame(minWidth: Metrics.touchTarget, minHeight: Metrics.touchTarget)
            .glassSurface(in: ControlShape(), interactive: true)
            .contentShape(ControlShape())
        }
        .buttonStyle(.pressable(haptic: true))
        .disabled(isStartingRadio)
        .accessibilityLabel(localization[.artistRadio])
        .accessibilityValue(isStartingRadio ? localization[.loading] : "")
    }

    private func startRadio() {
        guard !isStartingRadio, let audio else { return }
        isStartingRadio = true
        Task {
            await recommendations.startArtistRadio(
                name: name, deezerID: deezerID, audio: audio, toasts: toasts, localization: localization
            )
            isStartingRadio = false
        }
    }

    @ViewBuilder
    private func content(_ page: ArtistPage) -> some View {
        if page.isOffline {
            Text(localization[.artistOffline]).font(.footnote).foregroundStyle(.secondary)
        }
        if page.loadingPopular || !page.popular.isEmpty {
            SectionView(localization[.popular]) {
                if page.popular.count > 5 {
                    Button(localization[allPopular ? .showLess : .showAll]) { allPopular.toggle() }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: Metrics.touchTarget)
                }
            } content: {
                if page.loadingPopular {
                    LoadingRows(count: 5)
                } else {
                    TrackList(tracks: allPopular ? page.popular : Array(page.popular.prefix(5)),
                              queue: page.popular, linksArtist: false)
                }
            }
        }
        if !page.library.isEmpty {
            SectionView(localization[.library]) {
                if page.library.count > 5 {
                    ArtistDisclosure(count: page.library.count, expanded: $allLocal)
                }
            } content: {
                TrackList(tracks: allLocal ? page.library : Array(page.library.prefix(5)),
                          queue: page.library, linksArtist: false)
            }
            ArtistPlaylists(tracks: page.library)
        }
        if let listening, !listening.isEmpty {
            ArtistListeningSection(listening: listening)
        }
        ForEach(releaseGroups) { group in
            ArtistReleaseSection(group: group, artist: name)
        }
        if !page.related.isEmpty {
            SectionView(localization[.relatedArtists]) {
                CoverShelf(items: page.related.map { ArtistCard(name: $0.name, deezerID: $0.id, cover: $0.cover) }) {
                    ArtistCardLink(artist: $0)
                }
            }
        }
        if page.complete, page.artist == nil, !page.isOffline, page.library.isEmpty {
            EmptyStateView(symbolName: "music.mic", title: localization[.artistUnknown], text: localization[.artistUnknownText])
        }
    }
}

/// Artist in a shelf.
struct ArtistCard: Identifiable {
    let name: String
    let deezerID: Int64?
    let cover: String?
    var id: String { "\(name)-\(deezerID ?? 0)" }
}

struct ArtistCardLink: View {
    let artist: ArtistCard

    var body: some View {
        NavigationLink(value: AppRoute.artist(ArtistLink(name: artist.name, deezerID: artist.deezerID))) {
            CoverCard(track: .picture(artist.cover, seed: artist.name), title: artist.name, subtitle: "", isRound: true)
        }
        .buttonStyle(.pressable)
    }
}
