import SwiftUI

struct HomeScreen: View {
    @EnvironmentObject private var localization: LocalizationManager

    fileprivate static let shelfLimit = 12

    /// Grows with every pull, so that covers that have failed are tried again.
    @State private var refreshCount = 0

    var body: some View {
        TabScaffold(.home, title: localization[.home]) {
            ProfileButton()
        } content: {
            ResumeOffer()
            StartGrid().id(refreshCount)
            LazyVStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                HomeMixes()
                HomeReleases()
                HomeRecents()
            }
        }
        .modifier(HomeRefresh(refreshCount: $refreshCount))
    }
}

/// Service updates should not rebuild the tab scaffold.
private struct HomeRefresh: ViewModifier {
    @EnvironmentObject private var explore: ExploreService
    @Environment(\.libraryActions) private var library
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var stats: ListeningStatsService
    @Environment(\.isActiveTab) private var isActiveTab

    @Binding var refreshCount: Int
    private static let arrowSteps = 30

    func body(content: Content) -> some View {
        content
            .refreshable { await refresh() }
            .historyTask(id: isActiveTab) {
                guard isActiveTab else { return }
                await explore.loadMostPlayed()
                await stats.loadRecent()
            }
    }

    /// Tiles, mixes, releases and covers. The work goes on when the screen is left. The arrow is there for the first
    /// seconds, after that the button beside the mixes shows that something is still on its way.
    private func refresh() async {
        refreshCount += 1
        library?.retryCovers()
        await explore.loadMostPlayed()
        await stats.loadRecent()
        Task { [recommendations] in await recommendations.refresh(force: true) }
        for _ in 0..<Self.arrowSteps {
            guard (try? await Task.sleep(for: .milliseconds(200))) != nil else { return }
            if !recommendations.isRefreshing { return }
        }
    }
}

private struct HomeMixes: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore

    var body: some View {
        SectionView(localization[.mixes]) {
            RefreshButton(isRunning: recommendations.isRefreshing) {
                Task { await recommendations.refresh(force: true) }
            }
        } content: {
            if recommendations.mixes.isEmpty {
                HomeHint(key: .mixHint)
            } else {
                CoverShelf(items: recommendations.mixes) { mix in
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

private struct HomeReleases: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore

    var body: some View {
        SectionView(localization[.newReleases]) {
            // A refresh of the mixes looks for releases as well.
            RefreshButton(isRunning: recommendations.isCheckingReleases || recommendations.isRefreshing) {
                Task { await recommendations.checkReleases() }
            }
        } content: {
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
    @Environment(\.engine) private var audio
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var stats: ListeningStatsService

    var body: some View {
        SectionView(localization[.recents]) {
            if !stats.recent.isEmpty { SectionLink(title: localization[.showAll], route: .recents) }
        } content: {
            if stats.recent.isEmpty {
                HomeHint(key: .recentsEmpty)
            } else {
                CoverShelf(items: Array(stats.recent.prefix(HomeScreen.shelfLimit))) { track in
                    Button { audio?.play(track, in: stats.recent) } label: {
                        CoverCard(
                            track: track,
                            title: localization.title(of: track),
                            subtitle: localization.artist(of: track),
                            width: 116
                        )
                    }
                    .buttonStyle(.pressable(haptic: true))
                    .contextMenu { TrackMenu(track: track) }
                }
            }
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
