import SwiftUI

/// A single, feathered backdrop pass. Never stack materials: the second samples the first
/// material's tint, turning moving artwork into a flat grey bar.
struct TopEdgeBlur: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let strength: Double
    let solidThrough: CGFloat
    var feathersTop = false

    var body: some View {
        let edge = solidThrough
        let tail = 1 - edge
        let peak = strength * (feathersTop && !reduceTransparency ? 0.54 : 1)
        Rectangle()
            .fill(.ultraThinMaterial)
            .mask {
                LinearGradient(stops: [
                    .init(color: .black.opacity(feathersTop ? 0 : peak), location: 0),
                    .init(color: .black.opacity(feathersTop ? peak * 0.36 : peak), location: edge * 0.38),
                    .init(color: .black.opacity(peak), location: edge),
                    .init(color: .black.opacity(peak * 0.90), location: edge + tail * 0.19),
                    .init(color: .black.opacity(peak * 0.50), location: edge + tail * 0.5),
                    .init(color: .black.opacity(peak * 0.10), location: edge + tail * 0.81),
                    .init(color: .clear, location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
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
            let part = min(1, max(0, (geometry.contentOffset.y + geometry.contentInsets.top) / 32))
            return Double(part * part * (3 - 2 * part))
        } action: { _, value in
            if state.strength != value { state.strength = value }
        }
    }
}

/// Only these small views observe the first few points of travel. Keep the title outside both.
private struct EdgeLayer: View {
    @ObservedObject var state: TopEdgeState
    let barHeight: CGFloat
    let tail: CGFloat
    let isMask: Bool
    let overArtwork: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduced

    var body: some View {
        GeometryReader { proxy in
            // Some parents begin below the navigation bar and others include it. Extend
            // the mask over the external inset without adding a second status bar to the layout.
            let outside = min(160, max(0, proxy.frame(in: .global).minY))
            let edge = max(outside, proxy.safeAreaInsets.top) + barHeight
            let length = edge + tail
            if isMask {
                let t = overArtwork ? 0.62 + 0.38 * state.strength : state.strength
                let base = edge / length
                let span = 1 - base
                let reveal = reduced ? 0.0 : 0.21
                VStack(spacing: 0) {
                    LinearGradient(stops: [
                        .init(color: .black.opacity(1 - t), location: 0),
                        .init(color: .black.opacity(1 - t), location: base * 0.52),
                        .init(color: .black.opacity(1 - t + reveal * t), location: base),
                        .init(color: .black.opacity(1 - 0.52 * t), location: base + span * 0.33),
                        .init(color: .black.opacity(1 - 0.12 * t), location: base + span * 0.73),
                        .init(color: .black, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                    .frame(height: length)
                    Color.black
                }
                .padding(.top, -outside)
                .padding(.bottom, -proxy.safeAreaInsets.bottom)
            } else if !reduced && (overArtwork || state.strength > 0) {
                TopEdgeBlur(strength: overArtwork ? 1 : state.strength,
                            solidThrough: edge / length, feathersTop: !overArtwork)
                    .frame(height: length)
                    .offset(y: -outside)
            }
        }
        .allowsHitTesting(false)
    }
}

/// A system navigation bar already contributes its height to the safe area.
private struct ScrollingTopEdge: ViewModifier {
    let extraHeight: CGFloat
    var overArtwork = false
    private let tail: CGFloat = 72
    @State private var edgeState = TopEdgeState()

    func body(content: Content) -> some View {
        content
            .modifier(EdgeStrength(state: edgeState))
            .safeAreaPadding(.top, extraHeight)
            .mask { EdgeLayer(state: edgeState, barHeight: extraHeight, tail: tail, isMask: true, overArtwork: overArtwork) }
            .overlay { EdgeLayer(state: edgeState, barHeight: extraHeight, tail: tail, isMask: false, overArtwork: overArtwork) }
    }
}

extension View {
    func navigationTopEdge(artworkInset: CGFloat? = nil) -> some View {
        modifier(ScrollingTopEdge(extraHeight: artworkInset ?? 0))
    }

    /// For a scroll view: a bar without a surface floats above the content, which scrolls through below it up to the edge
    /// of the display and goes out of focus there. Used by screens that draw their own title.
    @ViewBuilder
    func floatingTopBar<Bar: View>(height: CGFloat = 52, overArtwork: Bool = false, @ViewBuilder _ bar: () -> Bar) -> some View {
        let edge = ScrollingTopEdge(extraHeight: height, overArtwork: overArtwork)
        let title = bar().frame(height: height)
        modifier(edge).overlay(alignment: .top) { title }
    }
}
