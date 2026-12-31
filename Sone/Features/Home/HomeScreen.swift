import SwiftUI

struct HomeScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.appDesign) private var design
    fileprivate static let shelfLimit = 12
    /// Grows with every pull, so that covers that have failed are tried again.
    @State private var refreshCount = 0
    @State private var layout = HomeLayout.load()
    @State private var editing = false

    var body: some View {
        TabScaffold(.home, title: localization[.home], homeRefresh: $refreshCount) {
            ProfileButton()
        } content: {
            LazyVStack(alignment: .leading, spacing: design == .blockworld ? 18 : Metrics.sectionSpacing) {
                ForEach(layout.visible, id: \.self) { section in
                    switch section {
                    case .pins: StartGrid()
                    case .resume: HomeResumeShelf(store: .shared, skipsShortcuts: layout[shows: .pins])
                    case .artists: HomeArtistRadio()
                    case .mixes: HomeMixes()
                    case .finds: HomeFinds()
                    case .releases: HomeReleases()
                    case .recent: HomeRecents()
                    case .charts: HomeTrends()
                    }
                }
                Button { editing = true } label: {
                    Label(localization[.editHome], systemImage: "slider.horizontal.3")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget)
                }
                .buttonStyle(.pressable)
            }
            .modifier(HomeArt(enabled: layout[shows: .finds]))
            .environment(\.coverRefresh, refreshCount)
        }
        .environment(\.homeStatusClearance, true)
        .modifier(ArtistRadioViewport())
        .sheet(isPresented: $editing) { HomeLayoutEditor(layout: $layout) }
    }
}

/// Service updates should not rebuild the tab scaffold.
struct HomeRefresh: ViewModifier {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var explore: ExploreService
    @Environment(\.libraryActions) private var library
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var stats: ListeningStatsService
    @Environment(\.isActiveTab) private var isActiveTab

    @Binding var refreshCount: Int
    @State private var pull = HomePull()
    @State private var busy = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Int.self) { geometry in
                let distance = -(geometry.contentOffset.y + geometry.contentInsets.top)
                return min(HomePull.threshold, max(0, Int(distance / 6)))
            } action: { _, progress in
                pull.update(progress)
            }
            .onScrollPhaseChange { _, phase in
                if phase == .interacting {
                    if isActiveTab && !busy { pull.begin() }
                } else if pull.finish() && !busy && isActiveTab {
                    busy = true
                    Task {
                        await refresh()
                        busy = false
                    }
                }
            }
            .onChange(of: isActiveTab) { _, active in
                if !active { _ = pull.finish() }
            }
            .overlay(alignment: .top) {
                if busy || pull.stage > 3 {
                    GeometryReader { geometry in
                        Group {
                            if busy { ProgressView() }
                            else {
                                Image(systemName: "arrow.clockwise")
                                    .rotationEffect(.degrees(Double(pull.stage - HomePull.threshold) * 24))
                                    .foregroundStyle(pull.stage == HomePull.threshold ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                            }
                        }
                        .frame(width: 38, height: 38)
                        .glassSurface(in: Circle())
                        .padding(.top, geometry.safeAreaInsets.top + 6)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(localization[.refresh])
                    }
                    .allowsHitTesting(false)
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: pull.ticks)
            .historyTask(id: isActiveTab) {
                guard isActiveTab else { return }
                await HomeResumeStore.shared.load()
                await explore.loadMostPlayed()
                await stats.loadRecent()
            }
    }

    private func refresh() async {
        refreshCount += 1
        library?.retryCovers()
        await HomeResumeStore.shared.load()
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
        let personal = mixes.filter { MixKind.personal.contains($0.kind) && $0.kind != .flow }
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
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Metrics.gap) {
                    HomeFlow()
                    PaperForEach(visible) { mix in
                        NavigationLink(value: AppRoute.mix(mix.kind)) {
                            MixCard(mix: mix, number: mix.kind.number(in: mixes))
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
            .scrollClipDisabled()
            .fadesAtSides(margin: Metrics.margin)
            if mixes.isEmpty { HomeHint(key: .mixHint) }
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
            SectionView(localization[.mixReleases]) {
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
                            subtitle: [item.artist, item.release.date.map(localization.day)].compactMap { $0 }.joined(separator: " · "),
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
                Text(localization[.showAll])
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: Metrics.touchTarget)
            }
            .buttonStyle(.pressable)
        } content: {
            ChartCountryMenu()
            ChartFilters()
            if !explore.chart.isEmpty {
                HomeTracks(tracks: Array(explore.chart.prefix(10)))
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
                    .modifier(PlayingMark(track: track))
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
