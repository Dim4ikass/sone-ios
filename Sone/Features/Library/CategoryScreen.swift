import SwiftUI

/// One category of the library.
struct CategoryScreen: View {
    let category: LibraryCategory

    var body: some View {
        switch category {
        case .favorites: FavoritesScreen()
        case .playlists: PlaylistsScreen()
        case .artists: ArtistsScreen()
        case .albums: AlbumsScreen()
        case .songs: SongsScreen()
        case .downloaded: DownloadedScreen()
        case .radio: RadioScreen()
        }
    }
}
