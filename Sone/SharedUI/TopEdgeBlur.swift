import SwiftUI

/// A live, variable-radius filter on iOS 18. The central portion of a screen never
/// needs to be sampled. Keep the entire height of the controls fully defocused.
private struct ProgressiveBlur: View {
    @Environment(\.accessibilityReduceTransparency) private var reduced
    @Environment(\.colorScheme) private var scheme
    let covered: CGFloat
    let reach: CGFloat

    var body: some View {
        Group {
            if reduced {
                (scheme == .dark ? Color.black : Color.white)
                    .mask { fade }
            } else {
                #if os(iOS)
                VariableBackdrop(reach: reach)
                #else
                Color.clear
                #endif
            }
        }
        .frame(height: covered + reach)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var fade: LinearGradient {
        LinearGradient(stops: [
            .init(color: .black, location: 0),
            .init(color: .black, location: covered / max(1, covered + reach)),
            .init(color: .clear, location: 1)
        ], startPoint: .top, endPoint: .bottom)
    }
}

/// Only the top edge samples the live view. Clamp before publishing the offset
/// so scrolling beyond the reach of the feather never rebuilds the backdrop.
private struct LegacyTopEdge: ViewModifier {
    let extraHeight: CGFloat
    let includesInset: Bool
    @State private var reach: CGFloat = 0

    init(extraHeight: CGFloat, includesInset: Bool) {
        self.extraHeight = extraHeight
        self.includesInset = includesInset
    }

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                EdgeRamp.reach(fromStart: geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, value in reach = value }
            .overlay {
                GeometryReader { proxy in
                    // A moving player already includes the status inset. Never let
                    // its global position enlarge the effect during dismissal.
                    let origin = max(0, proxy.frame(in: .global).minY)
                    let outside = includesInset || origin > 134 ? 0 : origin
                    let coveredTop = includesInset ? extraHeight : max(proxy.safeAreaInsets.top, outside + extraHeight)
                    if reach > 0 {
                        ProgressiveBlur(covered: coveredTop, reach: reach)
                            .offset(y: -outside)
                    }
                }
                .allowsHitTesting(false)
            }
    }
}

/// A queue, speed sheet or similar panel owns its header's intrinsic height.
private struct MeasuredBar<Bar: View>: ViewModifier {
    let bar: Bar
    @State private var height: CGFloat = 0

    init(bar: Bar) { self.bar = bar }

    func body(content: Content) -> some View {
        content
            .modifier(LegacyTopEdge(extraHeight: height, includesInset: true))
            .safeAreaInset(edge: .top, spacing: 0) {
                bar.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            }
    }
}

extension View {
    #if compiler(>=6.2)
    @available(iOS 26, *)
    private func nativeTopEdge() -> some View {
        scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectHidden(true, for: .bottom)
    }
    #endif

    @ViewBuilder
    func navigationTopEdge(artworkInset: CGFloat? = nil) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            nativeTopEdge()
                .safeAreaPadding(.top, artworkInset ?? 0)
        } else {
            modifier(LegacyTopEdge(extraHeight: artworkInset ?? 0, includesInset: false))
                .safeAreaPadding(.top, artworkInset ?? 0)
        }
        #else
        modifier(LegacyTopEdge(extraHeight: artworkInset ?? 0, includesInset: false))
            .safeAreaPadding(.top, artworkInset ?? 0)
        #endif
    }

    /// Keep a collapsing header's total content inset constant as the visible bar shrinks.
    @ViewBuilder
    func floatingTopBar<Bar: View>(height: CGFloat = 52, travel: CGFloat = 0, includesInset: Bool = false,
                                   @ViewBuilder _ bar: () -> Bar) -> some View {
        let visible = max(0, height - travel)
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            nativeTopEdge()
                .safeAreaPadding(.top, travel)
                .safeAreaBar(edge: .top, spacing: 0) { bar().frame(height: visible) }
        } else {
            modifier(LegacyTopEdge(extraHeight: visible, includesInset: includesInset))
                .safeAreaPadding(.top, height)
                .overlay(alignment: .top) { bar().frame(height: visible) }
        }
        #else
        modifier(LegacyTopEdge(extraHeight: visible, includesInset: includesInset))
            .safeAreaPadding(.top, height)
            .overlay(alignment: .top) { bar().frame(height: visible) }
        #endif
    }

    @ViewBuilder
    func queueTopBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            nativeTopEdge()
                .safeAreaBar(edge: .top, spacing: 0) { bar() }
        } else {
            modifier(MeasuredBar(bar: bar()))
        }
        #else
        modifier(MeasuredBar(bar: bar()))
        #endif
    }

    /// For scroll regions inside a sheet, drawer, or vertically stacked controls.
    /// Their global origin is not the height of a navigation bar.
    @ViewBuilder
    func sheetScrollEdges() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            nativeTopEdge()
                .safeAreaBar(edge: .top, spacing: 0) { Color.clear.frame(height: 1).allowsHitTesting(false) }
        } else {
            modifier(LegacyTopEdge(extraHeight: 0, includesInset: true))
        }
        #else
        modifier(LegacyTopEdge(extraHeight: 0, includesInset: true))
        #endif
    }
}
