import SwiftUI

/// Popular songs, releases from new to old and similar artists. The songs of the library are shown
/// without the network too.
struct ArtistScreen: View {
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
    /// The large name is out of sight, the navigation bar shows it instead.
    @State private var isCompact = false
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
            let screen = frame.size.height + frame.safeAreaInsets.top + frame.safeAreaInsets.bottom
            let height = max(230, min(520, screen * 0.52))
            // What the status bar and the navigation bar take. The portrait reaches up behind both of them.
            let top = max(0, frame.safeAreaInsets.top, frame.frame(in: .global).minY)
            // At rest the name stands on the portrait and only there.
            ScreenScaffold(title: isCompact ? name : "", artworkInset: top) {
                ArtistPortrait(name: name, page: page, height: height, topInset: top, scroll: scroll)
                    .padding(.horizontal, -Metrics.margin)
                    .padding(.top, -(Metrics.gap + top))
                    .padding(.bottom, -Metrics.gap)
                actions
                sections
            }
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                // Beyond the portrait nothing changes any more. Below zero the page is pulled down.
                let distance = (geometry.contentOffset.y + geometry.contentInsets.top).rounded()
                return max(-height, min(height + top, distance))
            } action: { _, distance in
                follow(distance, height: height)
            }
        }
        .task(id: Request(link: link, attempt: attempt)) {
            guard page == nil else { return }
            hasFailed = false
            do {
                let result = try await CatalogLoader.artist(link)
                if !Task.isCancelled {
                    releaseGroups = ArtistReleaseGroup.grouped(result.releases)
                    page = result
                }
            } catch { hasFailed = !Task.isCancelled }
        }
        // The revision of the library changes with likes, the history with every play.
        .historyTask(id: library.revision) {
            // The same name as for the songs of the library, so it works without the network too.
            let result = try? await LibraryDatabase.shared.artistListening(of: Credits.primary(link.name) ?? link.name)
            if !Task.isCancelled, let result { listening = result }
        }
    }

    private func follow(_ distance: CGFloat, height: CGFloat) {
        scroll.show(distance)
        let passed = ArtistScroll.passesName(distance, height: height)
        if isCompact != passed { isCompact = passed }
    }

    @ViewBuilder
    private var sections: some View {
        if let page {
            content(page)
        } else if hasFailed {
            EmptyStateView(
                symbolName: "exclamationmark.triangle",
                title: localization[.artistFailed],
                text: localization[.checkConnection],
                retry: { attempt += 1 }
            )
        } else {
            LoadingRows()
        }
    }

    private var actions: some View {
        let isFollowed = recommendations.isFollowed(name, id: deezerID)
        let queue = page?.popular.isEmpty == false ? page?.popular : page?.library
        // Always one row. In a long language or with large text the buttons lose their words, not their place.
        return ViewThatFits(in: .horizontal) {
            actionRow(queue: queue, isFollowed: isFollowed, namesFollow: true, namesRadio: true)
            actionRow(queue: queue, isFollowed: isFollowed, namesFollow: true, namesRadio: false)
            actionRow(queue: queue, isFollowed: isFollowed, namesFollow: false, namesRadio: false)
        }
    }

    private func actionRow(queue: [Track]?, isFollowed: Bool, namesFollow: Bool, namesRadio: Bool) -> some View {
        HStack(spacing: 8) {
            if let queue, let first = queue.first {
                RoundGlassButton(symbolName: "play.fill", title: localization[.play]) {
                    audio?.play(first, in: queue)
                }
            }
            followButton(isFollowed: isFollowed, isNamed: namesFollow)
            radioButton(isNamed: namesRadio)
        }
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
            await recommendations.toggleSubscription(name, id: deezerID, cover: page?.artist?.cover)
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
        if !page.popular.isEmpty {
            SectionView(localization[.popular]) {
                if page.popular.count > 5 {
                    Button(localization[allPopular ? .showLess : .showAll]) { allPopular.toggle() }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: Metrics.touchTarget)
                }
            } content: {
                TrackList(tracks: allPopular ? page.popular : Array(page.popular.prefix(5)),
                          queue: page.popular, linksArtist: false)
            }
        }
        if let listening, !listening.isEmpty {
            ArtistListeningSection(listening: listening)
        }
        ForEach(releaseGroups) { group in
            ArtistReleaseSection(group: group, artist: name)
        }
        if let artist = page.artist, !page.isOffline {
            ArtistBiography(artist: artist)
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
        if !page.related.isEmpty {
            SectionView(localization[.relatedArtists]) {
                CoverShelf(items: page.related.map { ArtistCard(name: $0.name, deezerID: $0.id, cover: $0.cover) }) {
                    ArtistCardLink(artist: $0)
                }
            }
        }
        if page.artist == nil, !page.isOffline, page.library.isEmpty {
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
