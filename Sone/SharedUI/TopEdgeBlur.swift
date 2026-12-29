import SwiftUI

/// Preserve full blur through the bottom of the controls, including on iOS 26.
struct TopEdgeBlur: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// From 0 to 1.
    let strength: Double

    let solidThrough: CGFloat
    private static let ends: [CGFloat] = [1, 0.66]

    var body: some View {
        ZStack(alignment: .top) {
            if !reduceTransparency {
                ForEach(Self.ends.indices, id: \.self) { index in
                    let end = solidThrough + (1 - solidThrough) * Self.ends[index]
                    // The mask lies on the material itself. On a group around it the blur would be lost, and so it would
                    // be with `opacity`: the strength is a part of the mask.
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .mask { fade(.black, from: solidThrough, to: end, opacity: strength) }
                }
            }
            TopEdgeTint(strength: strength * (reduceTransparency ? 1.6 : 1))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func fade(_ color: Color, from start: CGFloat, to end: CGFloat, opacity: Double) -> LinearGradient {
        // Eased, because the eye sees both ends of a straight one.
        LinearGradient(
            stops: [
                Gradient.Stop(color: color.opacity(opacity), location: start),
                Gradient.Stop(color: color.opacity(opacity * 0.74), location: start + (end - start) * 0.3),
                Gradient.Stop(color: color.opacity(opacity * 0.26), location: start + (end - start) * 0.7),
                Gradient.Stop(color: color.opacity(0), location: end)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// A breath of the color of the theme, so that a title stays readable on every picture.
struct TopEdgeTint: View {
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var colorScheme

    /// From 0 to 1.
    let strength: Double

    var body: some View {
        let isDark = colorScheme == .dark
        let color = design.tokens.palette(isDark: isDark).surface.color
        let top = min(1, (isDark ? 0.5 : 0.6) * strength)
        LinearGradient(
            stops: [
                Gradient.Stop(color: color.opacity(top), location: 0),
                Gradient.Stop(color: color.opacity(top * 0.8), location: 0.45),
                Gradient.Stop(color: color.opacity(top * 0.25), location: 0.8),
                Gradient.Stop(color: color.opacity(0), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Shared scroll progress held outside the scroll container so only the top overlay redraws when crossing the top zone.
@MainActor
private final class TopEdgeState: ObservableObject {
    @Published var strength: Double = 0
}

/// How far the content has gone below the bar, from 0 at rest to 1.
private struct EdgeStrength: ViewModifier {
    let state: TopEdgeState

    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: Double.self) { geometry in
            // Behind this distance nothing changes any more, so a long scroll does not redraw the screen. Before it
            // the blur grows in steps that are too small to be seen, not with every frame.
            let part = min(1, max(0, (geometry.contentOffset.y + geometry.contentInsets.top) / 14))
            return Double((part * 14).rounded() / 14)
        } action: { _, value in
            if state.strength != value { state.strength = value }
        }
    }
}

/// Isolated overlay that observes `TopEdgeState` without invalidating the scrolling content below it.
private struct TopEdgeOverlay: View {
    @ObservedObject var state: TopEdgeState
    let barHeight: CGFloat
    let gap: CGFloat
    private var tail: CGFloat { max(40, gap) }

    @State private var topInset: CGFloat = 0

    var body: some View {
        Color.clear
            .onGeometryChange(for: CGFloat.self) { geometry in
                max(geometry.safeAreaInsets.top, geometry.frame(in: .global).minY)
            } action: { inset in
                topInset = inset
            }
            .overlay(alignment: .top) {
                let edge = topInset + barHeight
                if state.strength > 0 {
                    TopEdgeBlur(strength: state.strength, solidThrough: edge / (edge + tail))
                        .frame(height: edge + tail)
                        .offset(y: -topInset)
                }
            }
            .allowsHitTesting(false)
    }
}

/// A system navigation bar already contributes its height to the safe area.
private struct ScrollingTopEdge: ViewModifier {
    let extraHeight: CGFloat
    let gap: CGFloat
    /// Kept, not observed here: updates stay isolated inside `TopEdgeOverlay`.
    @State private var edgeState = TopEdgeState()

    func body(content: Content) -> some View {
        content
            .modifier(EdgeStrength(state: edgeState))
            .safeAreaPadding(.top, extraHeight)
            .overlay { TopEdgeOverlay(state: edgeState, barHeight: extraHeight, gap: gap) }
    }
}

extension View {
    func navigationTopEdge() -> some View {
        modifier(ScrollingTopEdge(extraHeight: 0, gap: 24))
    }

    /// For a scroll view: a bar without a surface floats above the content, which scrolls through below it up to the edge
    /// of the display and goes out of focus there. Used by screens that draw their own title.
    @ViewBuilder
    func floatingTopBar<Bar: View>(height: CGFloat = 52, @ViewBuilder _ bar: () -> Bar) -> some View {
        let edge = ScrollingTopEdge(extraHeight: height, gap: Metrics.gap)
        let title = bar().frame(height: height)
        modifier(edge).overlay(alignment: .top) { title }
    }
}
