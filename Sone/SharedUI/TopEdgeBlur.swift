import SwiftUI

/// A single GPU-backed material over the live backdrop. The full-strength region includes
/// every control and the system inset. Only the extension toward the content tapers.
struct ProgressiveBlur: View {
    @Environment(\.accessibilityReduceTransparency) private var reduced
    @Environment(\.colorScheme) private var scheme
    let covered: CGFloat
    var bottom = false
    var reach: CGFloat = 28
    var tint: Color?

    var body: some View {
        let surface = tint ?? (scheme == .dark ? Color.black : Color.white)
        let depth = max(0, covered) + reach
        let edge = max(0, covered) / max(1, depth)
        let tail = 1 - edge
        Group {
            if reduced {
                surface
            } else {
                Rectangle()
                    .fill(bottom ? Material.ultraThin : Material.regular)
                    .overlay { surface.opacity(tint == nil ? 0.045 : 0.27) }
            }
        }
        .frame(height: depth)
        .mask {
            LinearGradient(stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: edge),
                .init(color: .black.opacity(0.984), location: edge + tail * 0.125),
                .init(color: .black.opacity(0.896), location: edge + tail * 0.25),
                .init(color: .black.opacity(0.725), location: edge + tail * 0.375),
                .init(color: .black.opacity(0.500), location: edge + tail * 0.50),
                .init(color: .black.opacity(0.275), location: edge + tail * 0.625),
                .init(color: .black.opacity(0.104), location: edge + tail * 0.75),
                .init(color: .black.opacity(0.016), location: edge + tail * 0.875),
                .init(color: .clear, location: 1)
            ], startPoint: bottom ? .bottom : .top, endPoint: bottom ? .top : .bottom)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// For a bar already measured by its parent, including sheets that start below the status area.
struct HeaderBlur: View {
    var tint: Color?

    var body: some View {
        GeometryReader { proxy in
            let outside = min(100, max(0, proxy.frame(in: .global).minY))
            ProgressiveBlur(covered: outside + proxy.size.height, tint: tint)
                .offset(y: -outside)
        }
        .allowsHitTesting(false)
    }
}

private struct ScrollEdge: ViewModifier {
    let extraHeight: CGFloat
    @State private var scrolled = false

    func body(content: Content) -> some View {
        content
            .withoutNativeTopEdge()
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 0
            } action: { _, value in scrolled = value }
            .safeAreaPadding(.top, extraHeight)
            .overlay {
                if scrolled {
                    GeometryReader { proxy in
                        let outside = min(160, max(0, proxy.frame(in: .global).minY))
                        let edge = max(outside, proxy.safeAreaInsets.top) + extraHeight
                        ProgressiveBlur(covered: edge)
                            .offset(y: -outside)
                    }
                    .allowsHitTesting(false)
                }
            }
    }
}

extension View {
    @ViewBuilder
    func withoutNativeTopEdge() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            scrollEdgeEffectHidden(true, for: .top)
        } else {
            self
        }
        #else
        self
        #endif
    }

    func navigationTopEdge(artworkInset: CGFloat? = nil) -> some View {
        modifier(ScrollEdge(extraHeight: artworkInset ?? 0))
    }

    func floatingTopBar<Bar: View>(height: CGFloat = 52, @ViewBuilder _ bar: () -> Bar) -> some View {
        modifier(ScrollEdge(extraHeight: height))
            .overlay(alignment: .top) { bar().frame(height: height) }
    }
}
