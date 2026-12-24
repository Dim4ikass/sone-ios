import SwiftUI

struct HomeScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var explore: ExploreService
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var stats: ListeningStatsService
    @Environment(\.isActiveTab) private var isActiveTab

    private struct History: Equatable {
        let isActive: Bool
        let revision: Int
    }

    private static let playlistCount = 4
    private static let shelfLimit = 12

    var body: some View {
        TabScaffold(.home, title: localization[.home]) {
            ProfileButton()
        } content: {
            playlists
            mixes
            newReleases
            recents
        }
        .task(id: History(isActive: isActiveTab, revision: library.historyRevision)) {
            guard isActiveTab else { return }
            await explore.loadMostPlayed()
            await stats.loadRecent()
        }
    }

    // MARK: - Playlists

    /// What is played most often. New playlists fill the places that are left.
    private var topPlaylists: [LibraryPlaylist] {
        let all = library.data.playlists
        let played = explore.mostPlayed.compactMap { entry in all.first { $0.id == entry.id } }
        let rest = all.filter { list in !played.contains { $0.id == list.id } }
        return Array((played + rest).prefix(Self.playlistCount))
    }

    private var playlists: some View {
        SectionView(localization[.mostPlayedPlaylists]) {
            let lists = topPlaylists
            if lists.isEmpty {
                VStack(alignment: .leading, spacing: Metrics.gap) {
                    hint(.homePlaylistsHint)
                    AccentButton(title: localization[.quickAdd], symbolName: "plus") { router.quickAdd = .menu }
                }
            } else {
                LazyVGrid(columns: CardGrid.columns, spacing: Metrics.gap) {
                    ForEach(lists) { list in
                        NavigationLink(value: AppRoute.playlist(list.id)) {
                            CompactCard(track: library.cover(of: list.entries), title: list.title)
                        }
                        .buttonStyle(.pressable)
                    }
                }
                .animation(Motion.smooth, value: lists.map(\.id))
            }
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
                        CoverCard(
                            track: mix.tracks.first,
                            title: localization[mix.kind.titleKey],
                            subtitle: String(format: localization[.trackCount], mix.tracks.count),
                            width: 156
                        )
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
