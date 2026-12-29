import Combine
import Foundation

/// Local to the window. Never goes through the synced design or wallpaper settings.
@MainActor
final class InterfaceChoice: ObservableObject {
    enum Mode: String { case classic, studio }

    private static let key = "ui.shell.v1"
    private let defaults: UserDefaults
    @Published private(set) var mode: Mode
    @Published var saveFailed = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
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
            if router.menuRoot == .settings { router.closeMenuScreen() }
        }
        if next == .classic {
            // Studio presents preferences in a tab. Classic owns them in its profile layer.
            for tab in AppTab.allCases {
                let path = router[path: tab]
                if let index = path.firstIndex(of: .settings) {
                    router[path: tab] = Array(path.prefix(index))
                }
            }
            if router.menuRoot == nil { router.openMenuScreen(.settings) }
        }
        mode = next
    }
}
