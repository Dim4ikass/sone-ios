import SwiftUI

/// The songs of one album, EP or single.
struct ReleaseScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    let release: DeezerRelease
    let artist: String
    var isSheet = false

    @State private var tracks: [Track]?
    @State private var hasFailed = false
    @State private var attempt = 0

    var body: some View {
        ScreenScaffold(title: release.title, showsMiniPlayer: !isSheet) {
            HStack(spacing: Metrics.margin) {
                CoverView(track: .picture(release.cover, seed: release.title)).frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 6) {
                    Text(release.title).font(.title3.weight(.bold)).lineLimit(3)
                    Text(artist).foregroundStyle(.secondary).lineLimit(1)
                    Text(localization.details(of: release)).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            if let tracks {
                if let first = tracks.first {
                    AccentButton(title: localization[.play], symbolName: "play.fill") { audio.play(first, in: tracks) }
                    TrackList(tracks: tracks, queue: tracks, linksArtist: false)
                } else {
                    Text(localization[.emptyList]).foregroundStyle(.secondary)
                }
            } else if hasFailed {
                Text(localization[.releaseFailed]).foregroundStyle(.secondary)
                Button(localization[.tryAgain]) { attempt += 1 }.frame(minHeight: Metrics.touchTarget)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task(id: attempt) {
            guard tracks == nil else { return }
            hasFailed = false
            do { tracks = try await CatalogLoader.tracks(of: release) } catch { hasFailed = !Task.isCancelled }
        }
    }
}
