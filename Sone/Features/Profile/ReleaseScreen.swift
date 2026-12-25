import SwiftUI

/// The songs of one album, EP or single.
struct ReleaseScreen: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore

    let release: DeezerRelease
    let artist: String

    @State private var tracks: [Track]?
    @State private var hasFailed = false
    @State private var attempt = 0

    var body: some View {
        ScreenScaffold(title: release.title) {
            HStack(spacing: Metrics.margin) {
                CoverView(track: .picture(release.cover, seed: release.title), size: .covering(110), showsProgress: true).frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 6) {
                    Text(release.title).font(.title3.weight(.bold)).lineLimit(3)
                    Text(artist).foregroundStyle(.secondary).lineLimit(1)
                    Text(localization.details(of: release)).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            if let tracks {
                if let first = tracks.first {
                    AccentButton(title: localization[.play], symbolName: "play.fill") { audio?.play(first, in: tracks) }
                    TrackList(tracks: tracks, queue: tracks, linksArtist: false)
                } else {
                    EmptyStateView(
                        symbolName: "music.note.list",
                        title: localization[.emptyList],
                        text: localization[.releaseEmptyText]
                    )
                }
            } else if hasFailed {
                EmptyStateView(
                    symbolName: "wifi.slash",
                    title: localization[.releaseFailed],
                    text: localization[.checkConnection],
                    retry: { attempt += 1 }
                )
            } else {
                LoadingRows()
            }
        }
        .task {
            // Opened is seen, no matter from where.
            guard let item = recommendations.releases.first(where: { $0.id == release.id }) else { return }
            await recommendations.markRead(item)
        }
        .task(id: attempt) {
            guard tracks == nil else { return }
            hasFailed = false
            do { tracks = try await CatalogLoader.tracks(of: release) } catch { hasFailed = !Task.isCancelled }
        }
    }
}
