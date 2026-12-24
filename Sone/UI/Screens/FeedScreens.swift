import SwiftUI

/// New releases of followed and often played artists, strictly from new to old.
struct ReleaseFeedScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore

    var body: some View {
        ScreenScaffold(title: localization[.newReleases]) {
            if !recommendations.subscriptions.isEmpty {
                SectionView(localization[.followedArtists]) {
                    CoverShelf(items: recommendations.subscriptions.map {
                        ArtistCard(name: $0.name, deezerID: $0.deezerID, cover: $0.cover)
                    }) { ArtistCardLink(artist: $0) }
                }
            }
            if recommendations.releases.isEmpty {
                EmptyStateView(symbolName: "bell", title: localization[.emptyList], text: localization[.newReleasesHint])
            }
            LazyVStack(spacing: 0) {
                ForEach(recommendations.releases) { item in
                    FollowedReleaseLink(item: item) {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 5) {
                                if item.isUnread { Circle().fill(.tint).frame(width: 7, height: 7) }
                                Text(item.artist).font(.caption).foregroundStyle(.secondary)
                            }
                            ReleaseRow(release: item.release)
                        }
                    }
                }
            }
        }
    }
}

/// Opens a release and marks it as seen.
struct FollowedReleaseLink<Label: View>: View {
    @EnvironmentObject private var recommendations: RecommendationStore
    let item: FollowedRelease
    @ViewBuilder let label: () -> Label

    var body: some View {
        NavigationLink {
            ReleaseScreen(release: item.release, artist: item.artist)
                .task { await recommendations.markRead(item) }
        } label: {
            label()
        }
        .buttonStyle(.pressable)
    }
}

/// What the recommendations leave out, with a way back.
struct DislikesScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore

    var body: some View {
        ScreenScaffold(title: localization[.dislikes]) {
            if recommendations.dislikes.isEmpty {
                EmptyStateView(symbolName: "minus.circle", title: localization[.emptyList], text: localization[.dislikesHint])
            }
            LazyVStack(spacing: 0) {
                ForEach(recommendations.dislikes) { entry in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.isArtist ? entry.artist : entry.title)
                            Text(entry.isArtist ? localization[.wholeArtist] : entry.artist)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                        Spacer(minLength: Metrics.gap)
                        Button(localization[.allowAgain]) { Task { await recommendations.remove(entry) } }
                            .font(.footnote.weight(.semibold))
                            .frame(minHeight: Metrics.touchTarget)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
