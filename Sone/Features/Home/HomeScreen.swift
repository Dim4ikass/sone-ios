import SwiftUI

struct HomeScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.appDesign) private var design

    fileprivate static let shelfLimit = 12

    /// Grows with every pull, so that covers that have failed are tried again.
    @State private var refreshCount = 0

    var body: some View {
        TabScaffold(.home, title: localization[.home]) {
            ProfileButton()
        } content: {
            VStack(spacing: design == .blockworld ? 14 : 18) {
                StartGrid().id(refreshCount)
                HomeFlow()
            }
            LazyVStack(alignment: .leading, spacing: design == .blockworld ? 18 : Metrics.sectionSpacing) {
                HomeMixes()
                HomeFinds()
                HomeReleases()
                HomeRecents()
                HomeTrends()
            }
        }
        .modifier(HomeRefresh(refreshCount: $refreshCount))
    }
}

/// Service updates should not rebuild the tab scaffold.
private struct HomeRefresh: ViewModifier {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var explore: ExploreService
    @Environment(\.libraryActions) private var library
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var stats: ListeningStatsService
    @Environment(\.isActiveTab) private var isActiveTab

    @Binding var refreshCount: Int

    func body(content: Content) -> some View {
        content
            .refreshable { await refresh() }
            .sensoryFeedback(.impact(weight: .light), trigger: refreshCount)
            .historyTask(id: isActiveTab) {
                guard isActiveTab else { return }
                await explore.loadMostPlayed()
                await stats.loadRecent()
            }
    }

    /// Keep the system pull indicator visible while the home data is refreshed.
    private func refresh() async {
        refreshCount += 1
        library?.retryCovers()
        async let charts: Void = explore.load(locale: localization.locale, force: true)
        async let recent: Void = stats.loadRecent()
        await recommendations.refresh(force: true)
        _ = await (charts, recent)
    }
}

private struct HomeMixes: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore

    @State private var expanded = false

    var body: some View {
        let mixes = recommendations.mixes
        let personal = mixes.filter { $0.kind == .daily || $0.kind == .weekly }
        let genres = mixes.filter { MixKind.genres.contains($0.kind) }
        let visible = personal + Array(genres.prefix(expanded ? genres.count : 4))
        SectionView(localization[.mixes]) {
            if genres.count > 4 {
                Button { expanded.toggle() } label: {
                    Text(localization[expanded ? .showLess : .showAll])
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: Metrics.touchTarget)
                }
                .buttonStyle(.pressable)
            }
        } content: {
            if visible.isEmpty {
                HomeHint(key: .mixHint)
            } else {
                CoverShelf(items: visible) { mix in
                    NavigationLink(value: AppRoute.mix(mix.kind)) {
                        MixCard(mix: mix)
                    }
                    .buttonStyle(.pressable)
                }
            }
            if let problem = recommendations.problem {
                Text(localization[problem]).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

private struct HomeFinds: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore

    var body: some View {
        if let mix = recommendations.mixes.first(where: { $0.kind == .releases }), !mix.tracks.isEmpty {
            SectionView(localization[.newFinds]) {
                SectionLink(title: localization[.showAll], route: .mix(.releases))
            } content: {
                HomeTracks(tracks: mix.tracks)
            }
        }
    }
}

private struct HomeReleases: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore

    var body: some View {
        SectionView(localization[.newReleases]) {
            if recommendations.releases.isEmpty {
                HomeHint(key: .newReleasesHint)
            } else {
                CoverShelf(items: Array(recommendations.releases.prefix(HomeScreen.shelfLimit))) { item in
                    FollowedReleaseLink(item: item) {
                        CoverCard(
                            track: .picture(item.release.cover, seed: item.release.title),
                            title: item.release.title,
                            subtitle: item.artist,
                            isNew: item.isUnread,
                            width: 156
                        )
                    }
                }
            }
        }
    }
}

private struct HomeRecents: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var stats: ListeningStatsService

    var body: some View {
        SectionView(localization[.recents]) {
            if !stats.recent.isEmpty { SectionLink(title: localization[.showAll], route: .recents) }
        } content: {
            if stats.recent.isEmpty {
                HomeHint(key: .recentsEmpty)
            } else {
                HomeTracks(tracks: stats.recent, width: 116)
            }
        }
    }
}

private struct HomeTrends: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var explore: ExploreService
    @Environment(\.isActiveTab) private var active

    var body: some View {
        SectionView(localization[.trends]) {
            NavigationLink(value: AppRoute.explore(.charts)) {
                HStack(spacing: 4) {
                    Image(systemName: "globe")
                    Text(explore.country?.name(in: localization.locale) ?? localization[.charts])
                        .lineLimit(1).frame(maxWidth: 130)
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: Metrics.touchTarget)
            }
            .buttonStyle(.pressable)
        } content: {
            if !explore.chart.isEmpty {
                HomeTracks(tracks: explore.chart)
            } else if let problem = explore.problem {
                HomeHint(key: problem)
            } else if explore.isLoading {
                ProgressView()
            } else {
                HomeHint(key: .emptyList)
            }
        }
        .task(id: active ? localization.locale.identifier : "") {
            if active { await explore.load(locale: localization.locale) }
        }
    }
}

private struct HomeTracks: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var localization: LocalizationManager
    let tracks: [Track]
    var width: CGFloat = 138

    var body: some View {
        CoverShelf(items: Array(tracks.prefix(HomeScreen.shelfLimit))) { track in
            Button { audio?.play(track, in: tracks) } label: {
                CoverCard(track: track, title: localization.title(of: track),
                          subtitle: localization.artist(of: track), width: width)
            }
            .buttonStyle(.pressable(haptic: true))
            .contextMenu { TrackMenu(track: track) }
        }
    }
}

private struct HomeHint: View {
    @EnvironmentObject private var localization: LocalizationManager
    let key: L10nKey

    var body: some View {
        Text(localization[key])
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
