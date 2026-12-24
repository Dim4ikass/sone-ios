import SwiftUI

/// Playlists of Deezer side by side.
struct PlaylistShelf: View {
    @EnvironmentObject private var localization: LocalizationManager

    let playlists: [DeezerPlaylist]

    var body: some View {
        CoverShelf(items: playlists) { playlist in
            NavigationLink(value: AppRoute.onlinePlaylist(playlist)) {
                CoverCard(
                    track: .picture(playlist.cover, seed: playlist.title),
                    title: playlist.title,
                    subtitle: String(format: localization[.trackCount], playlist.trackCount)
                )
            }
            .buttonStyle(.pressable)
        }
    }
}

/// Why the page is empty, with a button to try again.
struct ExploreProblem: View {
    @EnvironmentObject private var explore: ExploreService
    @EnvironmentObject private var localization: LocalizationManager

    let problem: L10nKey

    var body: some View {
        EmptyStateView(
            symbolName: "wifi.slash",
            title: localization[problem],
            text: localization[.checkConnection],
            retry: { Task { await explore.load(locale: localization.locale, force: true) } }
        )
    }
}

/// Songs that play as one list, with a button to start it.
struct PlayableList: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    let tracks: [Track]

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            AccentButton(title: localization[.play], symbolName: "play.fill") {
                if let first = tracks.first { audio.play(first, in: tracks) }
            }
            TrackList(tracks: tracks, queue: tracks)
        }
    }
}
