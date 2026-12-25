#if canImport(UIKit)
import SwiftUI
import UIKit

/// What the hardware and the status bar take from the display, asked from the window itself. For screens where nothing
/// may ever lie below the clock, even when SwiftUI hands them a safe area of zero.
@MainActor
enum WindowSafeArea {
    /// The larger one of what SwiftUI says and what the window says.
    static func atLeast(_ container: EdgeInsets) -> (top: CGFloat, bottom: CGFloat) {
        let window = current
        return (max(container.top, window.top), max(container.bottom, window.bottom))
    }

    /// Of all windows, because the key one can be that of the keyboard or none at all while a cover opens.
    private static var current: (top: CGFloat, bottom: CGFloat) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let active = scenes.filter { $0.activationState == .foregroundActive }
        var insets: (top: CGFloat, bottom: CGFloat) = (0, 0)
        for scene in active.isEmpty ? scenes : active {
            insets.top = max(insets.top, scene.statusBarManager?.statusBarFrame.height ?? 0)
            for window in scene.windows {
                insets.top = max(insets.top, window.safeAreaInsets.top)
                insets.bottom = max(insets.bottom, window.safeAreaInsets.bottom)
            }
        }
        return insets
    }
}
#endif
