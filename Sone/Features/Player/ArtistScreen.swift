import SwiftUI

/// Popular songs, releases from new to old and similar artists. The songs of the library are shown
/// without the network too.
struct ArtistScreen: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var toasts: ToastCenter

    let link: ArtistLink

    @State private var page: ArtistPage?
    @State private var hasFailed = false
    @State private var attempt = 0
    @State private var isStartingRadio = false
    @State private var allPopular = false
    @State private var allReleases = false
    @State private var allLocal = false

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
            ScreenScaffold(title: name) {
                let screen = frame.size.height + frame.safeAreaInsets.top + frame.safeAreaInsets.bottom
                ArtistPortrait(name: name, page: page, height: max(230, min(520, screen * 0.52)))
                    .padding(.horizontal, -Metrics.margin)
                    .padding(.top, -Metrics.gap)
                    .padding(.bottom, -Metrics.gap)
                actions
                sections
            }
        }
        .task(id: Request(link: link, attempt: attempt)) {
            guard page == nil else { return }
            hasFailed = false
            do {
                let result = try await CatalogLoader.artist(link)
                if !Task.isCancelled { page = result }
            } catch { hasFailed = !Task.isCancelled }
        }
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
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                if let queue, let first = queue.first {
                    RoundGlassButton(symbolName: "play.fill", title: localization[.play]) {
                        audio?.play(first, in: queue)
                    }
                }
                followButton(isFollowed: isFollowed)
                radioButton
            }
            VStack(alignment: .leading, spacing: 8) {
                if let queue, let first = queue.first {
                    AccentButton(title: localization[.play], symbolName: "play.fill") { audio?.play(first, in: queue) }
                }
                followButton(isFollowed: isFollowed)
                radioButton
            }
        }
    }

    private func followButton(isFollowed: Bool) -> some View {
        AccentButton(
            title: localization[isFollowed ? .following : .follow],
            symbolName: isFollowed ? "checkmark" : "plus"
        ) {
            Task {
                await recommendations.toggleSubscription(name, id: deezerID, cover: page?.artist?.cover)
            }
        }
        .accessibilityHint(localization[isFollowed ? .unfollowHint : .followHint])
    }

    private var radioButton: some View {
        Button(action: startRadio) {
            HStack(spacing: 6) {
                if isStartingRadio {
                    ProgressView()
                } else {
                    Image(systemName: "dot.radiowaves.left.and.right")
                }
                Text(localization[.artistRadio]).lineLimit(1)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16)
            .frame(minHeight: Metrics.touchTarget)
            .glassSurface(in: ControlShape(), interactive: true)
            .contentShape(ControlShape())
        }
        .buttonStyle(.pressable(haptic: true))
        .disabled(isStartingRadio)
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
        if !page.releases.isEmpty {
            SectionView(localization[.releases]) {
                if page.releases.count > 3 {
                    ArtistDisclosure(count: page.releases.count, expanded: $allReleases)
                }
            } content: {
                LazyVStack(spacing: 0) {
                    ForEach(allReleases ? page.releases : Array(page.releases.prefix(3)), id: \.id) { release in
                        NavigationLink(value: AppRoute.release(release, artist: name)) {
                            ReleaseRow(release: release)
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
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

struct ReleaseRow: View {
    @EnvironmentObject private var localization: LocalizationManager
    let release: DeezerRelease

    var body: some View {
        HStack(spacing: Metrics.gap) {
            CoverView(track: .picture(release.cover, seed: release.title), cornerRadius: Metrics.rowRadius, size: .row)
                .frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 2) {
                Text(release.title).font(.body.weight(.medium))
                Text(localization.details(of: release)).font(.subheadline).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: Metrics.gap)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}

extension LocalizationManager {
    /// "Single · 4 Dec 2026".
    func details(of release: DeezerRelease) -> String {
        let type: L10nKey
        switch release.type {
        case "single": type = .typeSingle
        case "ep": type = .typeEP
        case "compile": type = .typeCompilation
        default: type = .typeAlbum
        }
        return [self[type], release.date.map { day($0) }].compactMap { $0 }.joined(separator: " · ")
    }

    /// From YYYY-MM-DD.
    func day(_ text: String) -> String {
        day(text, Date.FormatStyle(date: .abbreviated, time: .omitted))
    }

    /// "6 August 2015", or "2015" when only the year is known.
    func releaseDate(_ text: String) -> String {
        text.count == 4 ? text : day(text, Date.FormatStyle(date: .long, time: .omitted))
    }

    /// - Parameter style: What to show of the date. Language and time zone are set here.
    func day(_ text: String, _ style: Date.FormatStyle) -> String {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard parts.count == 3, let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        else { return text }
        var style = style.locale(locale)
        style.calendar = calendar
        style.timeZone = .gmt
        return date.formatted(style)
    }
}
