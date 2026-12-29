import SwiftUI

/// iOS 18: sample the live backdrop only under the controls. Both masks have zero
/// slope at their ends. The outer, lighter material reaches further into the list.
private struct ProgressiveBlur: View {
    @Environment(\.accessibilityReduceTransparency) private var reduced
    @Environment(\.colorScheme) private var scheme
    let covered: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            if reduced {
                (scheme == .dark ? Color.black : Color.white)
                    .frame(height: covered + 30).mask { fade(30) }
            } else {
                Rectangle().fill(Material.ultraThin)
                    .frame(height: covered + 36).mask { fade(36) }
                Rectangle().fill(Material.ultraThin)
                    .frame(height: covered + 18).mask { fade(18) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func fade(_ reach: CGFloat) -> LinearGradient {
        let start = covered / max(1, covered + reach)
        let tail = 1 - start
        return LinearGradient(stops: [
            .init(color: .black, location: 0),
            .init(color: .black, location: start),
            .init(color: .black.opacity(0.984), location: start + tail * 0.125),
            .init(color: .black.opacity(0.896), location: start + tail * 0.25),
            .init(color: .black.opacity(0.725), location: start + tail * 0.375),
            .init(color: .black.opacity(0.500), location: start + tail * 0.50),
            .init(color: .black.opacity(0.275), location: start + tail * 0.625),
            .init(color: .black.opacity(0.104), location: start + tail * 0.75),
            .init(color: .black.opacity(0.016), location: start + tail * 0.875),
            .init(color: .clear, location: 1)
        ], startPoint: .top, endPoint: .bottom)
    }
}

/// A moving player already includes the status inset. Its screen position must
/// never add to the blur height during an interactive dismissal.
private struct LegacyEdge: ViewModifier {
    let extraHeight: CGFloat
    let includesInset: Bool
    @State private var scrolled = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 0
            } action: { _, value in scrolled = value }
            .safeAreaPadding(.top, extraHeight)
            .overlay {
                if scrolled {
                    GeometryReader { proxy in
                        let outside = includesInset ? 0 : min(160, max(0, proxy.frame(in: .global).minY))
                        let inset = includesInset ? 0 : max(outside, proxy.safeAreaInsets.top)
                        ProgressiveBlur(covered: inset + extraHeight).offset(y: -outside)
                    }
                    .allowsHitTesting(false)
                }
            }
    }
}

extension View {
    @ViewBuilder
    func navigationTopEdge(artworkInset: CGFloat? = nil) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            scrollEdgeEffectStyle(.soft, for: .top)
                .scrollEdgeEffectHidden(true, for: .bottom)
                .safeAreaPadding(.top, artworkInset ?? 0)
        } else {
            modifier(LegacyEdge(extraHeight: artworkInset ?? 0, includesInset: false))
        }
        #else
        modifier(LegacyEdge(extraHeight: artworkInset ?? 0, includesInset: false))
        #endif
    }

    /// Keep a collapsing header's total content inset constant as the visible bar shrinks.
    @ViewBuilder
    func floatingTopBar<Bar: View>(height: CGFloat = 52, travel: CGFloat = 0, includesInset: Bool = false,
                                   @ViewBuilder _ bar: () -> Bar) -> some View {
        let visible = max(0, height - travel)
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            scrollEdgeEffectStyle(.soft, for: .top)
                .scrollEdgeEffectHidden(true, for: .bottom)
                .safeAreaPadding(.top, travel)
                .safeAreaBar(edge: .top, spacing: 0) { bar().frame(height: visible) }
        } else {
            modifier(LegacyEdge(extraHeight: visible, includesInset: includesInset))
                .safeAreaPadding(.top, travel)
                .overlay(alignment: .top) { bar().frame(height: visible) }
        }
        #else
        modifier(LegacyEdge(extraHeight: visible, includesInset: includesInset))
            .safeAreaPadding(.top, travel)
            .overlay(alignment: .top) { bar().frame(height: visible) }
        #endif
    }

    @ViewBuilder
    func queueTopBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            scrollEdgeEffectStyle(.soft, for: .top)
                .safeAreaBar(edge: .top, spacing: 0) { bar() }
        } else {
            legacyQueueBar(bar)
        }
        #else
        legacyQueueBar(bar)
        #endif
    }

    private func legacyQueueBar<Bar: View>(_ bar: () -> Bar) -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            bar().background {
                GeometryReader { proxy in
                    let outside = min(100, max(0, proxy.frame(in: .global).minY))
                    ProgressiveBlur(covered: outside + proxy.size.height).offset(y: -outside)
                }
                .allowsHitTesting(false)
            }
        }
    }
}
