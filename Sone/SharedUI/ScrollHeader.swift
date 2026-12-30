import SwiftUI

/// Only publish the first few points of travel. The inset stays constant as the title leaves,
/// so content can reach the display edge without moving the back and close buttons.
enum ScrollHeader {
    static func visibility(at distance: CGFloat) -> Double {
        Double(min(1, max(0, 1 - distance / 12)))
    }
}

private struct HeaderVisibilityKey: EnvironmentKey {
    static let defaultValue = 1.0
}

private extension EnvironmentValues {
    var headerVisibility: Double {
        get { self[HeaderVisibilityKey.self] }
        set { self[HeaderVisibilityKey.self] = newValue }
    }
}

private struct ScrollingTitle: ViewModifier {
    @Environment(\.headerVisibility) private var visibility

    func body(content: Content) -> some View {
        content
            .opacity(visibility)
            .allowsHitTesting(visibility > 0)
            .accessibilityHidden(visibility == 0)
    }
}

private struct FloatingHeader<Bar: View>: ViewModifier {
    let bar: Bar
    @State private var visibility = 1.0

    init(bar: Bar) { self.bar = bar }

    func body(content: Content) -> some View {
        content
            .sheetScrollEdges()
            .onScrollGeometryChange(for: Double.self) { geometry in
                ScrollHeader.visibility(at: geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, value in visibility = value }
            .safeAreaInset(edge: .top, spacing: 0) {
                bar.environment(\.headerVisibility, visibility)
            }
    }
}

private struct NavigationHeader: ViewModifier {
    @State private var scrolled = false
    let title: String

    init(title: String) { self.title = title }

    func body(content: Content) -> some View {
        content
            .sheetScrollEdges()
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 0
            } action: { _, value in scrolled = value }
            .navigationTitle(scrolled ? "" : title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
    }
}

extension View {
    func navigationTopEdge(title: String) -> some View {
        modifier(NavigationHeader(title: title))
    }

    func floatingTopBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        modifier(FloatingHeader(bar: bar()))
    }

    func scrollingTitle() -> some View {
        modifier(ScrollingTitle())
    }

    /// Keep the system's edge effects off on both ends of a scrolling surface.
    @ViewBuilder
    func sheetScrollEdges() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            scrollEdgeEffectHidden(true, for: .all)
        } else {
            self
        }
        #else
        self
        #endif
    }
}
