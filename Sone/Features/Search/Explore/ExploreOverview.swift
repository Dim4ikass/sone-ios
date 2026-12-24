import SwiftUI

/// The search page before anything was typed: four tiles, the radio, playlists from the internet and the ones that are played
/// most often here.
struct ExploreOverview: View {
    @EnvironmentObject private var explore: ExploreService
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.isActiveTab) private var isActiveTab

    private struct Request: Equatable {
        let isActive: Bool
        let language: AppLanguage
        let revision: Int
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
            LazyVGrid(columns: CardGrid.columns, spacing: Metrics.gap) {
                ForEach(ExploreTopic.allCases) { topic in
                    NavigationLink(value: AppRoute.explore(topic)) {
                        TopicTile(
                            title: localization[topic.titleKey],
                            subtitle: subtitle(of: topic),
                            cover: cover(of: topic)
                        )
                    }
                    .buttonStyle(.pressable(haptic: true))
                }
            }

            RadioTile()
            onlinePlaylists

            SectionView(localization[.mostPlayedPlaylists]) {
                if explore.mostPlayed.isEmpty {
                    Text(localization[.mostPlayedEmpty]).font(.subheadline).foregroundStyle(.secondary)
                } else {
                    CoverShelf(items: explore.mostPlayed) { item in
                        NavigationLink(value: AppRoute.playlist(item.id)) {
                            CoverCard(
                                track: cover(of: item),
                                title: item.title,
                                subtitle: String(format: localization[.trackCount], item.trackCount)
                            )
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
        }
        .task(id: Request(isActive: isActiveTab, language: localization.language, revision: library.historyRevision)) {
            guard isActiveTab else { return }
            // On its own, so that a quick change of the tab does not break off a request that is half done.
            Task { await explore.load(locale: localization.locale) }
        }
    }

    private var onlinePlaylists: some View {
        SectionView(localization[.popularPlaylists]) {
            if !explore.trends.playlists.isEmpty {
                PlaylistShelf(playlists: explore.trends.playlists)
            } else if explore.isLoading {
                ProgressView().frame(maxWidth: .infinity, minHeight: 140)
            } else if let problem = explore.problem {
                ExploreProblem(problem: problem)
            }
        }
    }

    // MARK: - Tiles

    /// What is behind the tile right now.
    private func subtitle(of topic: ExploreTopic) -> String {
        switch topic {
        case .charts: return explore.country.flatMap { $0.name(in: localization.locale) } ?? ""
        case .trends: return explore.trends.songs.first.map { localization.title(of: $0) } ?? ""
        case .genres: return explore.genres.prefix(3).map(\.name).joined(separator: ", ")
        case .artists: return explore.trends.artists.prefix(3).map(\.name).joined(separator: ", ")
        }
    }

    private func cover(of topic: ExploreTopic) -> Track? {
        switch topic {
        case .charts: return explore.chart.first
        case .trends: return explore.trends.songs.first
        case .genres: return explore.genres.first { $0.cover != nil }.map { .picture($0.cover, seed: $0.name) }
        case .artists: return explore.trends.artists.first.map { .picture($0.cover, seed: $0.name) }
        }
    }

    private func cover(of item: PlayedPlaylist) -> Track? {
        library.data.playlists.first { $0.id == item.id }.flatMap { library.cover(of: $0.entries) }
    }
}

/// Glass tile with a cover that leans out of its corner.
private struct TopicTile: View {
    let title: String
    let subtitle: String
    let cover: Track?

    private static let coverSize: CGFloat = 74

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.headline)
                .minimumScaleFactor(0.8)
            Text(subtitle.isEmpty ? " " : subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .contentTransition(.opacity)
        }
        .lineLimit(1)
        .padding(Metrics.gap)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .background(alignment: .bottomTrailing) {
            if let cover {
                CoverView(track: cover, cornerRadius: 10, size: .row)
                    .frame(width: Self.coverSize, height: Self.coverSize)
                    .rotationEffect(.degrees(18))
                    .offset(x: 14, y: 18)
                    .transition(.opacity)
            }
        }
        .animation(Motion.reveal, value: cover?.id)
        .clipShape(shape)
        .contentShape(shape)
        .glassSurface(in: shape)
        .accessibilityElement(children: .combine)
    }
}
