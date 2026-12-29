import Combine
import Foundation

/// Local to the window. Never goes through the synced design or wallpaper settings.
@MainActor
final class InterfaceChoice: ObservableObject {
    enum Mode: String { case classic, studio }

    private static let key = "ui.shell.v1"
    private static let photoKey = "ui.studio.photo"
    /// Studio only knows its black canvas and the user's photo. The wallpapers belong to the classic designs.
    @Published var showsStudioPhoto: Bool {
        didSet { defaults.set(showsStudioPhoto, forKey: Self.photoKey) }
    }

    private let defaults: UserDefaults
    @Published private(set) var mode: Mode
    @Published var saveFailed = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Before, Studio showed the wallpaper of the classic design. Of those only a photo stays.
        showsStudioPhoto = defaults.object(forKey: Self.photoKey) as? Bool
            ?? (defaults.bool(forKey: "ui.studio.wallpaper") && defaults.string(forKey: "settings.wallpaper") == "photo")
        mode = defaults.string(forKey: Self.key).flatMap(Mode.init(rawValue:)) ?? .classic
    }

    func select(_ next: Mode, router: AppRouter) {
        guard next != mode else { return }
        defaults.set(next.rawValue, forKey: Self.key)
        guard defaults.string(forKey: Self.key) == next.rawValue else {
            saveFailed = true
            return
        }
        // Settings live in the active tab in Studio and above it in classic.
        // Transfer the visible branch, leaving every other tab's history alone.
        if next == .studio {
            router.isDrawerOpen = false
            if let root = router.menuRoot, root.isSettings {
                let path = router[path: router.tab]
                let start = path.firstIndex(where: { $0.isSettings }) ?? path.endIndex
                router[path: router.tab] = Array(path.prefix(start)) + [root] + router.menuPath
                router.closeMenuScreen()
            }
        } else if router.menuRoot == nil {
            let path = router[path: router.tab]
            if let start = path.firstIndex(where: { $0.isSettings }) {
                router[path: router.tab] = Array(path.prefix(start))
                router.openMenuScreen(path[start])
                router.menuPath = Array(path.dropFirst(start + 1))
            }
        }
        mode = next
    }
}
