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

private struct PlaybackCoveredKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Only actual occlusion stops playback clocks. Decorative effects can pause during the lift.
    var playbackCovered: Bool {
        get { self[PlaybackCoveredKey.self] }
        set { self[PlaybackCoveredKey.self] = newValue }
    }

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
            // The page container hides inactive tabs. Start with readable content on the first frame.
            .opacity(presence == .hidden && !reduceMotion ? 0.7 : 1)
            .offset(y: presence == .hidden && !reduceMotion ? 5 : 0)
            .animation(presence == .shown && !reduceMotion ? Motion.tab : nil, value: presence)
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
