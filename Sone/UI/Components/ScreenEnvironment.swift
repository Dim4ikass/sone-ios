import SwiftUI

private struct IsActiveTabKey: EnvironmentKey {
    static let defaultValue = true
}

private struct BarHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// False on the screens of a tab that is not shown at the moment.
    var isActiveTab: Bool {
        get { self[IsActiveTabKey.self] }
        set { self[IsActiveTabKey.self] = newValue }
    }

    /// Height of the mini player and the tab bar, which float above the content. 0 in sheets.
    var barHeight: CGFloat {
        get { self[BarHeightKey.self] }
        set { self[BarHeightKey.self] = newValue }
    }
}

/// Content of a tab rises softly into place when the tab is chosen. The background stays where it is.
private struct TabEntrance: ViewModifier {
    @Environment(\.isActiveTab) private var isActive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isActive ? 1 : 0)
            .offset(y: isActive || reduceMotion ? 0 : 12)
            .animation(isActive ? Motion.smooth : nil, value: isActive)
    }
}

/// Nothing may ever end up below the mini player and the tab bar.
private struct BarClearance: ViewModifier {
    @Environment(\.barHeight) private var barHeight

    func body(content: Content) -> some View {
        content.safeAreaPadding(.bottom, barHeight)
    }
}

extension View {
    func tabEntrance() -> some View { modifier(TabEntrance()) }
    func clearsBars() -> some View { modifier(BarClearance()) }
}
