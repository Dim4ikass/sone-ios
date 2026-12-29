import Combine
import Foundation

enum AppTab: Hashable, CaseIterable {
    case home
    case search
    case library
}

/// Every screen that can be opened on top of a tab, see `RouteView`.
enum AppRoute: Hashable {
    case stats, recents, updates
    case settings(SettingsPage)
    case equalizer, dislikes, releases
    case mix(MixKind)
    case playlist(String)
    case folder(String)
    case smartPlaylist(SmartPlaylist)
    case category(LibraryCategory)
    case album(LibraryAlbum)
    case artist(ArtistLink)
    case release(DeezerRelease, artist: String)
    case explore(ExploreTopic)
    case genre(DeezerGenre)
    case onlinePlaylist(DeezerPlaylist)
    case studioStation(RadioStation)
    case studioRadio(StudioRadioSeed)

    var isSettings: Bool {
        if case .settings = self { return true }
        return false
    }
}

/// Where the sheet behind "+" starts.
enum QuickAddPage: Identifiable {
    case menu, create, load
    /// Songs from a text or a file with their names.
    case names
    var id: Self { self }
}

@MainActor
final class AppRouter: ObservableObject {
    @Published private(set) var tab: AppTab = .home
    /// What is open on top of each tab. A tab keeps its place while another one is shown.
    @Published private var paths: [AppTab: [AppRoute]] = [:]
    @Published var isPlayerPresented = false
    /// Orientation and the background follow completed presentations, not the tap that starts one.
    @Published var playerHasEntered = false
    @Published var isDrawerOpen = false
    @Published var quickAdd: QuickAddPage?
    /// The screen that was opened from the menu of the profile. It covers the tabs together with their bar.
    @Published private(set) var menuRoot: AppRoute?
    /// What is open on top of `menuRoot`.
    @Published var menuPath: [AppRoute] = []

    /// Only the first screen of a tab can be swiped to the side.
    var isAtFirstScreen: Bool { menuRoot == nil && paths[tab, default: []].isEmpty }

    /// What is open on top of a tab, for its `NavigationStack`.
    subscript(path tab: AppTab) -> [AppRoute] {
        get { paths[tab] ?? [] }
        set { paths[tab] = newValue }
    }

    /// A tap on the current tab leads back to its first screen.
    func select(_ tab: AppTab) {
        closeMenuScreen()
        if tab == self.tab {
            if paths[tab]?.isEmpty == false { paths[tab] = [] }
        } else {
            self.tab = tab
        }
    }

    /// Opens a screen above the one that is shown. The player and the sheets make way for it.
    func open(_ route: AppRoute) {
        isPlayerPresented = false
        isDrawerOpen = false
        quickAdd = nil
        // Two quick taps must not open the same screen twice.
        if let menuRoot {
            guard (menuPath.last ?? menuRoot) != route else { return }
            menuPath.append(route)
        } else {
            guard paths[tab]?.last != route else { return }
            paths[tab, default: []].append(route)
        }
    }

    func openPlaylist(_ id: String) {
        if tab != .library { select(.library) }
        open(.playlist(id))
    }

    /// The first screen of the app, with nothing on top of it.
    func reset() {
        closeMenuScreen()
        paths = [:]
        tab = .home
        isPlayerPresented = false
        isDrawerOpen = false
        quickAdd = nil
    }

    /// Opens a screen from the menu of the profile. The menu stays open below it until it is covered.
    func openMenuScreen(_ route: AppRoute) {
        guard menuRoot == nil else { return }
        menuPath = []
        menuRoot = route
    }

    func closeMenuScreen() {
        guard menuRoot != nil else { return }
        menuRoot = nil
        menuPath = []
    }
}
