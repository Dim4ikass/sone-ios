import SwiftUI

struct HomeScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter

    private let recentLimit = 12

    var body: some View {
        ScreenScaffold(title: localization[.home]) {
            TestToneCard()

            SectionView(localization[.recentlyAdded]) {
                if library.tracks.isEmpty {
                    emptyLibrary
                } else {
                    RecentShelf(tracks: Array(library.tracks.prefix(recentLimit)))
                }
            }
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

/// Horizontal row of covers.
private struct RecentShelf: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    let tracks: [Track]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: Metrics.gap) {
                ForEach(tracks) { track in
                    Button {
                        audio.play(track, in: tracks)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            CoverView(track: track)
                                .padding(.bottom, 6)
                            Text(localization.title(of: track))
                                .font(.subheadline.weight(.medium))
                            Text(localization.artist(of: track))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                        .frame(width: 140)
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
        .scrollClipDisabled()
    }
}
