import SwiftUI

/// Searches the library, YouTube, SoundCloud and Deezer at the same time. Without a query it shows the last ones and what is popular.
struct SearchScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var search: SearchStore

    @State private var attempt = 0

    private struct Request: Equatable {
        let query: String
        let attempt: Int
        let localOnly: Bool
    }

    private var isIdle: Bool { search.query.allSatisfy(\.isWhitespace) }

    var body: some View {
        TabScaffold(.search, title: localization[.search]) {
            ProfileButton()
        } content: {
            SearchField(text: $search.query)
                .onSubmit { search.remember() }
            if isIdle {
                SearchHistoryList().id(search.session).transition(.opacity)
                ExploreOverview().transition(.opacity)
            } else if search.hasPlaylistLink {
                LinkImportCard(link: search.query).transition(.opacity)
            } else {
                if !PlaylistLink.isLink(search.query) {
                    VStack(alignment: .leading, spacing: 0) {
                        SearchFilterChips(selection: $search.filter)
                        if search.filter == .all { ExternalSearchMenu(query: search.query) }
                    }
                    .transition(.opacity)
                }
                SearchResults { attempt += 1 }.transition(.opacity)
            }
        }
        .animation(Motion.reveal, value: isIdle)
        .task(id: Request(query: search.query, attempt: attempt, localOnly: search.filter == .library)) { await search.search() }
    }
}

/// Rows of tracks that play as one queue.
struct TrackList: View {
    @EnvironmentObject private var library: LibraryStore

    let tracks: [Track]
    let queue: [Track]
    var linksArtist = true
    var allowsSwipes = false
    var onPlay: ((Track) -> Void)? = nil

    var body: some View {
        let downloaded = Set(library.data.downloads)
        let liked = allowsSwipes ? Set(library.data.favorites) : []
        LazyVStack(spacing: 0) {
            ForEach(tracks) { track in
                let row = TrackRow(
                    track: track, queue: queue, linksArtist: linksArtist, isDownloaded: downloaded.contains(track.id),
                    isLiked: liked.contains(track.id), onPlay: onPlay
                )
                if allowsSwipes {
                    row.modifier(TrackSwipes(track: track, isLiked: liked.contains(track.id)))
                } else {
                    row
                }
            }
        }
        .listCard(isShown: !tracks.isEmpty)
    }
}
