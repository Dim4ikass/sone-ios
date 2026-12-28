import SwiftUI

/// How much of a tab can be seen.
enum TabPresence {
    case hidden
    /// Looks in from the side while the finger moves the pages.
    case beside
    case shown
}

private struct TabPresenceKey: EnvironmentKey {
    static let defaultValue = TabPresence.shown
}

private struct BarHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private struct VisualsPausedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Stop visual timers and signal sampling while a higher layer covers this screen.
    var visualsPaused: Bool {
        get { self[VisualsPausedKey.self] }
        set { self[VisualsPausedKey.self] = newValue }
    }

    var tabPresence: TabPresence {
        get { self[TabPresenceKey.self] }
        set { self[TabPresenceKey.self] = newValue }
    }

    /// False on the screens of a tab that is not shown at the moment.
    var isActiveTab: Bool { tabPresence == .shown }

    /// Height of the mini player and the tab bar, which float above the content. 0 in sheets.
    var barHeight: CGFloat {
        get { self[BarHeightKey.self] }
        set { self[BarHeightKey.self] = newValue }
    }
}

/// Content of a tab rises softly into place when the tab is chosen. The background stays where it is.
/// A page that was pulled in from the side is there already.
private struct TabEntrance: ViewModifier {
    @Environment(\.tabPresence) private var presence
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(presence == .hidden ? 0 : 1)
            .offset(y: presence == .hidden && !reduceMotion ? 12 : 0)
            .animation(presence == .shown ? Motion.smooth : nil, value: presence)
            // Keep the fade anchored to the safe edge while the content rises.
            // Only the stationary wallpaper should reach behind the status icons.
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: 16)
                    Color.black
                }
                .padding(.top, -14)
                .padding(.bottom, -400)
            }
    }
}

/// Nothing may ever end up below the mini player and the tab bar.
private struct BarClearance: ViewModifier {
    @Environment(\.barHeight) private var barHeight

    func body(content: Content) -> some View {
        content.safeAreaPadding(.bottom, barHeight)
    }
}

/// A tap on an empty place or the start of scrolling puts the keyboard away. Buttons and fields keep their taps.
private struct KeyboardDismissal: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollDismissesKeyboard(.immediately)
            .onTapGesture { UIApplication.shared.endEditing() }
    }
}

extension UIApplication {
    /// Puts the keyboard away, whichever field it belongs to.
    func endEditing() {
        for scene in connectedScenes {
            (scene as? UIWindowScene)?.windows.forEach { $0.endEditing(true) }
        }
    }
}

extension View {
    func tabEntrance() -> some View { modifier(TabEntrance()) }
    func clearsBars() -> some View { modifier(BarClearance()) }
    /// For scroll views with text fields.
    func dismissesKeyboard() -> some View { modifier(KeyboardDismissal()) }
}
