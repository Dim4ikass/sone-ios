import SwiftUI

/// The screen of a route.
struct RouteView: View {
    let route: AppRoute

    var body: some View {
        switch route {
        case .stats: StatsScreen()
        case .recents: RecentsScreen()
        case .updates: UpdatesScreen()
        case .settings: SettingsScreen()
        case .equalizer: EqualizerScreen()
        case .dislikes: DislikesScreen()
        case .releases: ReleaseFeedScreen()
        case .mix(let kind): MixScreen(kind: kind)
        case .playlist(let id): PlaylistScreen(id: id)
        case .folder(let id): PlaylistFolderScreen(id: id)
        case .smartPlaylist(let list): SmartPlaylistScreen(list: list)
        case .category(let category): CategoryScreen(category: category)
        case .album(let album): AlbumScreen(album: album)
        case .artist(let link): ArtistScreen(link: link)
        case .release(let release, let artist): ReleaseScreen(release: release, artist: artist)
        case .explore(let topic): ExploreTopicScreen(topic: topic)
        case .genre(let genre): GenreScreen(genre: genre)
        case .onlinePlaylist(let playlist): OnlinePlaylistScreen(playlist: playlist)
        case .studioStation: CategoryScreen(category: .radio)
        case .studioPreference: SettingsScreen()
        case .studioRadio(let seed):
            if let artist = seed.artist { ArtistScreen(link: artist) }
            else { CategoryScreen(category: .songs) }
        }
    }
}
