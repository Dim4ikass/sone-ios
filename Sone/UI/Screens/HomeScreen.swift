import SwiftUI

struct HomeScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var router: AppRouter

    private let recentLimit = 12

    var body: some View {
        ScreenScaffold(title: localization[.home]) {
            mixes
            newReleases

            SectionView(localization[.recentlyAdded]) {
                if library.tracks.isEmpty {
                    emptyLibrary
                } else {
                    let tracks = Array(library.tracks.prefix(recentLimit))
                    CoverShelf(items: tracks) { track in
                        Button { audio.play(track, in: tracks) } label: {
                            CoverCard(
                                track: track,
                                title: localization.title(of: track),
                                subtitle: localization.artist(of: track)
                            )
                        }
                        .buttonStyle(.pressable)
                        .contextMenu { TrackMenu(track: track) }
                    }
                }
            }

            TestToneCard()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SettingsScreen()
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel(localization[.settings])
            }
        }
    }

    private var mixes: some View {
        SectionView(localization[.mixes]) {
            if recommendations.mixes.isEmpty {
                if recommendations.isRefreshing {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 24)
                } else {
                    Text(localization[.mixHint]).font(.subheadline).foregroundStyle(.secondary)
                }
            } else {
                CoverShelf(items: recommendations.mixes) { mix in
                    NavigationLink {
                        MixScreen(kind: mix.kind)
                    } label: {
                        CoverCard(
                            track: mix.tracks[0],
                            title: localization[mix.kind.titleKey],
                            subtitle: String(format: localization[.trackCount], mix.tracks.count)
                        )
                    }
                    .buttonStyle(.pressable)
                }
            }
            if let problem = recommendations.problem {
                Text(localization[problem]).font(.footnote).foregroundStyle(.secondary)
            }
            Button {
                Task { await recommendations.refresh(force: true) }
            } label: {
                Label(localization[.refreshMixes], systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: Metrics.touchTarget)
            }
            .disabled(recommendations.isRefreshing)
        }
    }

    /// From new to old, the same order as in the full list.
    private var newReleases: some View {
        SectionView(localization[.newReleases]) {
            if recommendations.releases.isEmpty {
                Text(localization[.newReleasesHint]).font(.subheadline).foregroundStyle(.secondary)
            } else {
                CoverShelf(items: Array(recommendations.releases.prefix(recentLimit))) { item in
                    FollowedReleaseLink(item: item) {
                        CoverCard(
                            track: .picture(item.release.cover, seed: item.release.title),
                            title: item.release.title,
                            subtitle: item.artist,
                            isNew: item.isUnread
                        )
                    }
                }
            }
            if !recommendations.releases.isEmpty || !recommendations.subscriptions.isEmpty {
                NavigationLink(localization[.showAll]) { ReleaseFeedScreen() }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: Metrics.touchTarget)
            }
        }
    }

    private var emptyLibrary: some View {
        VStack(spacing: 0) {
            EmptyStateView(
                symbolName: "music.note",
                title: localization[.libraryEmptyTitle],
                text: localization[.libraryEmptyText]
            )
            Button(localization[.openLibrary]) { router.tab = .library }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: Metrics.touchTarget)
                .padding(.bottom, Metrics.gap)
        }
        .frame(maxWidth: .infinity)
        .glassPanel()
    }
}

/// Plays the synthesized chords, no files needed.
private struct TestToneCard: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    private var isCurrent: Bool { audio.currentTrack == .testTone }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: Metrics.gap) {
                CoverView(track: .testTone)
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text(localization[.soundCheck]).font(.headline)
                    Text(localization[.soundCheckHint])
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            AccentButton(
                title: localization[isCurrent && audio.isActive ? .pause : .testToneTitle],
                symbolName: isCurrent && audio.isActive ? "pause.fill" : "play.fill"
            ) {
                if isCurrent {
                    audio.togglePlayPause()
                } else {
                    audio.playTestTone()
                }
            }
        }
        .padding(Metrics.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel()
    }
}
