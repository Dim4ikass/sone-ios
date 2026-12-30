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
                    .background { NavigationUnderlay(edge: .top) }
            }
    }
}

/// Keep the entire measured control row clear of scrolling detail. Only the extension
/// into the content fades out, so taller controls and the home indicator stay covered.
private struct NavigationUnderlay: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var choice: InterfaceChoice
    let edge: VerticalEdge

    private var length: CGFloat { edge == .bottom ? 40 : 24 }

    var body: some View {
        Group {
            if reduceTransparency {
                choice.mode == .studio ? Studio.background : design.tokens.palette(isDark: scheme == .dark).surface.color
            } else {
                Rectangle().fill(Material.regular)
            }
        }
        .mask {
            VStack(spacing: 0) {
                if edge == .bottom { fade }
                Rectangle()
                if edge == .top { fade }
            }
        }
        .padding(edge == .top ? .bottom : .top, -length)
        .ignoresSafeArea(edges: edge == .top ? .top : .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var fade: some View {
        LinearGradient(colors: [.black, .black.opacity(0.86), .black.opacity(0.5), .black.opacity(0.14), .clear],
                       startPoint: edge == .top ? .top : .bottom, endPoint: edge == .top ? .bottom : .top)
            .frame(height: length)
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
    func navigationUnderlay() -> some View {
        frame(maxWidth: .infinity).background { NavigationUnderlay(edge: .bottom) }
    }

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
