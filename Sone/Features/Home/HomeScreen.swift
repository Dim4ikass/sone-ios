import SwiftUI

struct HomeScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var explore: ExploreService
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var stats: ListeningStatsService
    @Environment(\.isActiveTab) private var isActiveTab

    private struct History: Equatable {
        let isActive: Bool
        let revision: Int
    }

    private static let shelfLimit = 12
    /// Six seconds of the arrow, see `refresh`.
    private static let arrowSteps = 30

    /// Grows with every pull, so that covers that have failed are tried again.
    @State private var refreshCount = 0

    var body: some View {
        TabScaffold(.home, title: localization[.home]) {
            ProfileButton()
        } content: {
            StartGrid().id(refreshCount)
            mixes
            newReleases
            recents
        }
        .refreshable { await refresh() }
        .task(id: History(isActive: isActiveTab, revision: library.historyRevision)) {
            guard isActiveTab else { return }
            await explore.loadMostPlayed()
            await stats.loadRecent()
        }
    }

    /// Tiles, mixes, releases and covers. The work goes on when the screen is left. The arrow is there for the first
    /// seconds, after that the button beside the mixes shows that something is still on its way.
    private func refresh() async {
        refreshCount += 1
        library.retryCovers()
        await explore.loadMostPlayed()
        await stats.loadRecent()
        Task { [recommendations] in await recommendations.refresh(force: true) }
        for _ in 0..<Self.arrowSteps {
            guard (try? await Task.sleep(for: .milliseconds(200))) != nil else { return }
            if !recommendations.isRefreshing { return }
        }
    }

    // MARK: - Recommendations

    private var mixes: some View {
        SectionView(localization[.mixes]) {
            RefreshButton(isRunning: recommendations.isRefreshing) {
                Task { await recommendations.refresh(force: true) }
            }
        } content: {
            if recommendations.mixes.isEmpty {
                hint(.mixHint)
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

    /// From new to old, the same order as in the full list.
    private var newReleases: some View {
        SectionView(localization[.newReleases]) {
            // A refresh of the mixes looks for releases as well.
            RefreshButton(isRunning: recommendations.isCheckingReleases || recommendations.isRefreshing) {
                Task { await recommendations.checkReleases() }
            }
        } content: {
            if recommendations.releases.isEmpty {
                hint(.newReleasesHint)
            } else {
                CoverShelf(items: Array(recommendations.releases.prefix(Self.shelfLimit))) { item in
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

    // MARK: - Recently played

    private var recents: some View {
        SectionView(localization[.recents]) {
            if !stats.recent.isEmpty { SectionLink(title: localization[.showAll], route: .recents) }
        } content: {
            if stats.recent.isEmpty {
                hint(.recentsEmpty)
            } else {
                CoverShelf(items: Array(stats.recent.prefix(Self.shelfLimit))) { track in
                    Button { audio.play(track, in: stats.recent) } label: {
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

    private func hint(_ key: L10nKey) -> some View {
        Text(localization[key])
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
