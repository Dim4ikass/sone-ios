import SwiftUI

/// Lets scrolling content go out of focus below a floating title, more and more towards the edge of the display. Without
/// a lower edge and only as strong as the content has moved: at rest there is nothing to see. For iOS 18, on iOS 26 the
/// system does this itself, see `floatingTopBar`.
struct TopEdgeBlur: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// From 0 to 1.
    let strength: Double

    /// Where each layer begins to fade and where it ends. A material blurs the ones below it once more, so three thin
    /// layers of different length become a blur that grows.
    private static let layers: [(solid: CGFloat, end: CGFloat)] = [(0.45, 1), (0.25, 0.85), (0.05, 0.65)]

    var body: some View {
        ZStack(alignment: .top) {
            if !reduceTransparency {
                ForEach(Self.layers.indices, id: \.self) { index in
                    let layer = Self.layers[index]
                    // The mask lies on the material itself. On a group around it the blur would be lost, and so it would
                    // be with `opacity`: the strength is a part of the mask.
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .mask { fade(.black, from: layer.solid, to: layer.end, opacity: strength) }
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
            let part = min(1, max(0, (geometry.contentOffset.y + geometry.contentInsets.top) / 28))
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
    let isBlurred: Bool

    @State private var topInset: CGFloat = 0

    var body: some View {
        Color.clear
            .onGeometryChange(for: CGFloat.self) { geometry in
                max(geometry.safeAreaInsets.top, geometry.frame(in: .global).minY)
            } action: { inset in
                topInset = inset
            }
            .overlay(alignment: .top) {
                effect
                    .frame(height: topInset + barHeight + gap)
                    .offset(y: -topInset)
            }
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private var effect: some View {
        if isBlurred {
            TopEdgeBlur(strength: state.strength)
        } else {
            TopEdgeTint(strength: state.strength * 0.7)
        }
    }
}

/// Anchor the fade to the actual greeting. A safe-area bar can include its own scroll edge,
/// which otherwise stacks with the material and cuts through the last line of the heading.
private struct GreetingEdge: View {
    @ObservedObject var state: TopEdgeState
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            let top = max(0, proxy.frame(in: .global).minY)
            let height = top + proxy.size.height + 30
            let fade = min(1, 50 / height)
            if state.strength > 0 {
                Rectangle()
                    .fill(reduceTransparency
                          ? AnyShapeStyle(design.tokens.palette(isDark: scheme == .dark).surface.color)
                          : AnyShapeStyle(.regularMaterial))
                    .frame(height: height)
                    .mask {
                        LinearGradient(stops: [
                            .init(color: .black.opacity(state.strength), location: 1 - fade),
                            .init(color: .black.opacity(state.strength * 0.84), location: 1 - fade * 0.72),
                            .init(color: .black.opacity(state.strength * 0.20), location: 1 - fade * 0.30),
                            .init(color: .clear, location: 1)
                        ], startPoint: .top, endPoint: .bottom)
                    }
                    .offset(y: -top)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct GreetingBar<Bar: View>: ViewModifier {
    let height: CGFloat
    let title: Bar
    @State private var edgeState = TopEdgeState()

    func body(content: Content) -> some View {
        content
            .modifier(EdgeStrength(state: edgeState))
            .safeAreaPadding(.top, height)
            .overlay(alignment: .top) {
                title.frame(height: height)
                    .background { GreetingEdge(state: edgeState) }
            }
    }
}

/// A system navigation bar already contributes its height to the safe area.
private struct ScrollingTopEdge: ViewModifier {
    let extraHeight: CGFloat
    let gap: CGFloat
    /// Kept, not observed here: updates stay isolated inside `TopEdgeOverlay`.
    @State private var edgeState = TopEdgeState()

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            content
                .modifier(EdgeStrength(state: edgeState))
                .scrollEdgeEffectStyle(.soft, for: .top)
                // The insets of the content contain the bar already.
                .overlay { TopEdgeOverlay(state: edgeState, barHeight: 0, gap: gap, isBlurred: false) }
        } else {
            blurred(content)
        }
        #else
        blurred(content)
        #endif
    }

    private func blurred(_ content: Content) -> some View {
        content
            .modifier(EdgeStrength(state: edgeState))
            .safeAreaPadding(.top, extraHeight)
            .overlay { TopEdgeOverlay(state: edgeState, barHeight: extraHeight, gap: gap, isBlurred: true) }
    }
}

extension View {
    func navigationTopEdge() -> some View {
        modifier(ScrollingTopEdge(extraHeight: 0, gap: 24))
    }

    /// For a scroll view: a bar without a surface floats above the content, which scrolls through below it up to the edge
    /// of the display and goes out of focus there. Used by screens that draw their own title.
    @ViewBuilder
    func floatingTopBar<Bar: View>(height: CGFloat = 52, protectsHeading: Bool = false, @ViewBuilder _ bar: () -> Bar) -> some View {
        if protectsHeading {
            modifier(GreetingBar(height: height, title: bar()))
        } else {
            let edge = ScrollingTopEdge(extraHeight: height, gap: Metrics.gap)
            let title = bar().frame(height: height)
            #if compiler(>=6.2)
            if #available(iOS 26, *) {
                modifier(edge).safeAreaBar(edge: .top, spacing: 0) { title }
            } else {
                modifier(edge).overlay(alignment: .top) { title }
            }
            #else
            modifier(edge).overlay(alignment: .top) { title }
            #endif
        }
    }
}
