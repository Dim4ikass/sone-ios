import Combine
import Foundation

enum AppTab: Hashable, CaseIterable {
    case home
    case search
    case library
}

/// Leads to the page of an artist. The number is known when the link comes from Deezer.
struct ArtistLink: Hashable {
    let name: String
    var deezerID: Int64? = nil
}

/// Every screen that can be opened on top of a tab, see `RouteView`.
enum AppRoute: Hashable {
    case stats, recents, updates, settings
    case equalizer, dislikes, releases
    case mix(MixKind)
    case playlist(String)
    case category(LibraryCategory)
    case album(LibraryAlbum)
    case artist(ArtistLink)
    case release(DeezerRelease, artist: String)
    case explore(ExploreTopic)
    case genre(DeezerGenre)
    case onlinePlaylist(DeezerPlaylist)
}

/// Where the sheet behind "+" starts.
enum QuickAddPage: Identifiable {
    case menu, create, load
    var id: Self { self }
}

@MainActor
final class AppRouter: ObservableObject {
    @Published private(set) var tab: AppTab = .home
    /// What is open on top of each tab. A tab keeps its place while another one is shown.
    @Published private var paths: [AppTab: [AppRoute]] = [:]
    @Published var isPlayerPresented = false
    @Published var isDrawerOpen = false
    @Published var quickAdd: QuickAddPage?

    /// What is open on top of a tab, for its `NavigationStack`.
    subscript(path tab: AppTab) -> [AppRoute] {
        get { paths[tab] ?? [] }
        set { paths[tab] = newValue }
    }

    /// A tap on the current tab leads back to its first screen.
    func select(_ tab: AppTab) {
        if tab == self.tab {
            if paths[tab]?.isEmpty == false { paths[tab] = [] }
        } else {
            self.tab = tab
        }
    }

    /// Opens a screen on the current tab. Whatever covers the tab makes way for it.
    func open(_ route: AppRoute) {
        isPlayerPresented = false
        isDrawerOpen = false
        quickAdd = nil
        // Two quick taps must not open the same screen twice.
        guard paths[tab]?.last != route else { return }
        paths[tab, default: []].append(route)
    }
}
