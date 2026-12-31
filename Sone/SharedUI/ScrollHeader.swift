import SwiftUI

/// Only publish the first few points of travel while a secondary title recedes.
enum ScrollHeader {
    static let start = "scroll.start"

    /// A parent that has already consumed the status inset reports zero here.
    /// Its global origin must never be added again as another inset.
    static func tabInset(safeTop: CGFloat) -> CGFloat {
        max(0, safeTop)
    }

    static func visibility(at distance: CGFloat) -> Double {
        Double(min(1, max(0, 1 - distance / 12)))
    }

    /// Only screens with fixed actions need a boundary. Tabs scroll all the way to the display edge.
    nonisolated static func viewport(in rect: CGRect, bottom: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + max(0, bottom))
    }
}

/// One full-height viewport shared by the three main pages in both interfaces.
/// The first row, its initial clearance and the feed always travel together.
struct TabScroll<Header: View, Content: View>: View {
    let header: Header
    let content: Content

    var body: some View {
        GeometryReader { container in
            let top = ScrollHeader.tabInset(safeTop: container.safeAreaInsets.top)
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: top).id(ScrollHeader.start)
                    header
                    content
                }
                .background { FeedMomentum() }
            }
            .withoutScrollEffects()
            .ignoresSafeArea(edges: .top)
        }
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
        // Keep essential detail and player actions available while the list moves.
        VStack(spacing: 0) {
            bar.environment(\.headerVisibility, visibility)
                .fixedSize(horizontal: false, vertical: true)
            content
                .sheetScrollEdges()
                .onScrollGeometryChange(for: Double.self) { geometry in
                    ScrollHeader.visibility(at: geometry.contentOffset.y + geometry.contentInsets.top)
                } action: { _, value in visibility = value }
        }
    }
}

private struct ScrollBoundary: Shape {
    let bottom: CGFloat

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(ScrollHeader.viewport(in: rect, bottom: bottom))
        return path
    }
}

private struct ScrollEdges: ViewModifier {
    @Environment(\.barHeight) private var barHeight

    func body(content: Content) -> some View {
        content.clipShape(ScrollBoundary(bottom: barHeight)).withoutScrollEffects()
    }
}

private extension View {
    @ViewBuilder func withoutScrollEffects() -> some View {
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
    func sheetScrollEdges() -> some View {
        modifier(ScrollEdges())
    }
}
