import SwiftUI

/// What lies between a floating header and the content that scrolls below it: a blur whose radius grows towards the
/// top of the display, and a trace of shade that keeps the title readable on a bright cover.
/// Everything behind the header is fully blurred. The transition only starts below its lower edge.
private struct HeaderBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduced
    @Environment(\.colorScheme) private var scheme
    let reach: CGFloat

    private static let ramp = (0...8).map { step in
        (location: CGFloat(step) / 8, weight: Double(EdgeRamp.weight(1 - CGFloat(step) / 8)))
    }

    var body: some View {
        ZStack {
            if !reduced { VariableBackdrop(reach: reach) }
            shade.opacity(Double(EdgeRamp.strength(at: reach)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var shade: some View {
        let isDark = scheme == .dark
        let color = isDark ? Color.black : Color.white
        let alpha = reduced ? 1 : (isDark ? 0.24 : 0.32)
        return VStack(spacing: 0) {
            color.opacity(alpha)
            LinearGradient(
                stops: Self.ramp.map { Gradient.Stop(color: color.opacity(alpha * $0.weight), location: $0.location) },
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: reach)
            Color.clear.frame(height: EdgeRamp.length - reach)
        }
    }
}

/// The bar owns its backdrop, so both always share one lower edge, wherever a page, a panel or a moving player puts it.
private struct FloatingHeader<Bar: View>: ViewModifier {
    let travel: CGFloat
    let bar: Bar
    @State private var reach: CGFloat = 0

    init(travel: CGFloat, bar: Bar) {
        self.travel = travel
        self.bar = bar
    }

    func body(content: Content) -> some View {
        content
            .hidesSystemEdges()
            .modifier(EdgeDistance(reach: $reach))
            .safeAreaPadding(.top, travel)
            .safeAreaInset(edge: .top, spacing: 0) {
                bar.background {
                    HeaderBackdrop(reach: reach)
                        .padding(.bottom, -EdgeRamp.length)
                        .ignoresSafeArea(edges: .top)
                }
            }
    }
}

/// Ends with the first rows below the header, so a long list never publishes its offset.
private struct EdgeDistance: ViewModifier {
    @Binding var reach: CGFloat

    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: CGFloat.self) { geometry in
            EdgeRamp.step(fromStart: geometry.contentOffset.y + geometry.contentInsets.top)
        } action: { _, value in reach = value }
    }
}

/// iOS 18 has no edge effect of its own for a list that begins below other controls.
private struct PanelEdge: ViewModifier {
    @State private var reach: CGFloat = 0

    init() {}

    func body(content: Content) -> some View {
        content
            .modifier(EdgeDistance(reach: $reach))
            .overlay(alignment: .top) {
                HeaderBackdrop(reach: reach).frame(height: EdgeRamp.length + 1)
            }
    }
}

extension View {
    /// The soft edge of iOS 26 leaves text readable behind a large title. Two effects on top of each other would
    /// also show where each of them ends.
    @ViewBuilder
    fileprivate func hidesSystemEdges() -> some View {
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

    /// For screens with the navigation bar of the system. `artworkInset` is the height of the bars where a picture
    /// begins at the very top of the display.
    func navigationTopEdge(artworkInset: CGFloat? = nil) -> some View {
        modifier(FloatingHeader(travel: 0, bar: Color.clear.frame(height: artworkInset ?? 1).allowsHitTesting(false)))
    }

    /// Keep a collapsing header's total content inset constant as the visible bar shrinks.
    func floatingTopBar<Bar: View>(height: CGFloat = 52, travel: CGFloat = 0,
                                   @ViewBuilder _ bar: () -> Bar) -> some View {
        modifier(FloatingHeader(travel: travel, bar: bar().frame(height: max(0, height - travel))))
    }

    /// The header of a panel, as high as its content.
    func queueTopBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        modifier(FloatingHeader(travel: 0, bar: bar()))
    }

    /// For lists inside a sheet, drawer, or below other controls. No text lies above them, so the system's own
    /// soft edge is enough.
    @ViewBuilder
    func sheetScrollEdges() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            scrollEdgeEffectStyle(.soft, for: .top)
                .scrollEdgeEffectHidden(true, for: .bottom)
                .safeAreaBar(edge: .top, spacing: 0) { Color.clear.frame(height: 1).allowsHitTesting(false) }
        } else {
            modifier(PanelEdge())
        }
        #else
        modifier(PanelEdge())
        #endif
    }
}
