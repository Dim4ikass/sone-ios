import Combine
import Foundation

/// Local to the window. Never goes through the synced design or wallpaper settings.
@MainActor
final class InterfaceChoice: ObservableObject {
    enum Mode: String { case classic, studio }

    private static let key = "ui.shell.v1"
    private static let wallpaperKey = "ui.studio.wallpaper"
    @Published var showsStudioWallpaper: Bool {
        didSet { defaults.set(showsStudioWallpaper, forKey: Self.wallpaperKey) }
    }

    func enableStudioWallpaper() {
        if mode == .studio && !showsStudioWallpaper { showsStudioWallpaper = true }
    }

    private let defaults: UserDefaults
    @Published private(set) var mode: Mode
    @Published var saveFailed = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        showsStudioWallpaper = defaults.bool(forKey: Self.wallpaperKey)
        mode = defaults.string(forKey: Self.key).flatMap(Mode.init(rawValue:)) ?? .classic
    }

    func select(_ next: Mode, router: AppRouter) {
        guard next != mode else { return }
        defaults.set(next.rawValue, forKey: Self.key)
        guard defaults.string(forKey: Self.key) == next.rawValue else {
            saveFailed = true
            return
        }
        // Keep the selected tab and its independent path, dismiss only the settings overlay.
        if next == .studio {
            router.isDrawerOpen = false
            if router.menuRoot?.isSettings == true { router.closeMenuScreen() }
        }
        if next == .classic {
            // Studio presents preferences in a tab. Classic owns them in its profile layer.
            for tab in AppTab.allCases {
                let path = router[path: tab]
                if let index = path.firstIndex(where: { $0.isSettings }) {
                    router[path: tab] = Array(path.prefix(index))
                }
            }
            if router.menuRoot == nil { router.openMenuScreen(.settings(.appearance)) }
        }
        mode = next
    }
}
