import SwiftUI

/// What is popular in one genre.
struct GenreScreen: View {
    @EnvironmentObject private var explore: ExploreService
    @EnvironmentObject private var localization: LocalizationManager

    let genre: DeezerGenre

    @State private var trends: GenreTrends?
    @State private var problem: L10nKey?
    @State private var attempt = 0

    var body: some View {
        ScreenScaffold(title: genre.name) {
            if let trends {
                if !trends.playlists.isEmpty {
                    SectionView(localization[.popularPlaylists]) { PlaylistShelf(playlists: trends.playlists) }
                }
                if !trends.artists.isEmpty {
                    SectionView(localization[.popularArtists]) {
                        CoverShelf(items: trends.artists.map {
                            ArtistCard(name: $0.name, deezerID: $0.id, cover: $0.cover)
                        }) { ArtistCardLink(artist: $0) }
                    }
                }
                if !trends.songs.isEmpty {
                    SectionView(localization[.trends]) { PlayableList(tracks: trends.songs) }
                }
                if trends.playlists.isEmpty, trends.artists.isEmpty, trends.songs.isEmpty {
                    EmptyStateView(
                        symbolName: "music.note.list",
                        title: localization[.emptyList],
                        text: localization[.exploreFailed]
                    )
                }
            } else if let problem {
                EmptyStateView(
                    symbolName: "wifi.slash",
                    title: localization[problem],
                    text: localization[.checkConnection],
                    retry: { attempt += 1 }
                )
            } else {
                LoadingRows()
            }
        }
        .task(id: attempt) {
            guard trends == nil else { return }
            problem = nil
            do {
                trends = try await explore.trends(of: genre.id)
            } catch {
                if !Task.isCancelled { problem = ExploreService.message(for: error) }
            }
        }
    }
}
