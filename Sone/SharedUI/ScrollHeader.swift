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
    @Environment(\.homeStatusClearance) private var home
    @Environment(\.barHeight) private var barHeight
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
                .padding(.bottom, max(0, barHeight))
                .background { FeedMomentum() }
            }
            .withoutScrollEffects()
            .modifier(HomeStatusSpace(enabled: home, top: top))
            .ignoresSafeArea(edges: .top)
        }
    }
}

private struct HomeStatusKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var homeStatusClearance: Bool {
        get { self[HomeStatusKey.self] }
        set { self[HomeStatusKey.self] = newValue }
    }
}

/// Reveal the existing wallpaper only at the status glyphs. The scroll view, including its
/// gesture area and the centre between the glyphs, still reaches the very top of the display.
private struct HomeStatusSpace: ViewModifier {
    let enabled: Bool
    let top: CGFloat

    @ViewBuilder func body(content: Content) -> some View {
        if enabled {
            content.mask { HomeStatusCutouts(top: top).fill(Color.white, style: FillStyle(eoFill: true)) }
        } else {
            content
        }
    }
}

struct HomeStatusCutouts: Shape {
    let top: CGFloat

    /// Older phones place the clock in the middle, with a carrier on the left.
    nonisolated static func regions(width: CGFloat, top: CGFloat) -> [CGRect] {
        guard top > 0, width > 0 else { return [] }
        if top <= 24 {
            let side = min(112, width * 0.30)
            let clock = min(66, width * 0.20)
            return [CGRect(x: 0, y: 0, width: side, height: top),
                    CGRect(x: (width - clock) / 2, y: 0, width: clock, height: top),
                    CGRect(x: width - side, y: 0, width: side, height: top)]
        }
        let height = min(25, top * 0.58)
        let y = top * 0.55 - height / 2
        let clock = min(84, width * 0.215)
        let indicators = min(112, width * 0.285)
        return [CGRect(x: width * 0.16 - clock / 2, y: y, width: clock, height: height),
                CGRect(x: width * 0.83 - indicators / 2, y: y, width: indicators, height: height)]
    }

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        for area in Self.regions(width: rect.width, top: top) {
            let radius = area.height / 2
            path.addRoundedRect(in: area.offsetBy(dx: rect.minX, dy: rect.minY),
                                cornerSize: CGSize(width: radius, height: radius))
        }
        return path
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

/// Move the buttons with the cover so they cannot cover the title or the seek handle.
/// Only the compact transport returns while the user is reading the details.
private struct PlayerTopBar<Bar: View>: ViewModifier {
    let bar: Bar
    let compact: Bool
    @State private var travel: CGFloat = 0

    init(bar: Bar, compact: Bool) {
        self.bar = bar
        self.compact = compact
    }

    func body(content: Content) -> some View {
        content.sheetScrollEdges()
            .overlay(alignment: .top) {
                bar.fixedSize(horizontal: false, vertical: true)
                    .offset(y: compact ? 0 : -travel)
            }
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                min(180, max(0, geometry.contentOffset.y + geometry.contentInsets.top))
            } action: { _, value in travel = value }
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

extension View {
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

    /// Player views include any initial clearance inside their scroll content.
    func playerTopBar<Bar: View>(compact: Bool, @ViewBuilder _ bar: () -> Bar) -> some View {
        modifier(PlayerTopBar(bar: bar(), compact: compact))
    }

    func scrollingTitle() -> some View {
        modifier(ScrollingTitle())
    }

    /// Keep the system's edge effects off on both ends of a scrolling surface.
    func sheetScrollEdges() -> some View {
        modifier(ScrollEdges())
    }
}
