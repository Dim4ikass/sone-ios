import SwiftUI

/// iOS 18: filter the backdrop only. Never mask the list itself or blur header controls.
struct TopEdgeBlur: View {
    @Environment(\.accessibilityReduceTransparency) private var reduced
    @Environment(\.colorScheme) private var scheme
    let strength: Double
    let edge: CGFloat

    var body: some View {
        let length = edge + 14
        let start = max(0, edge - 24) / length
        let span = 1 - start
        Rectangle()
            .fill(.ultraThinMaterial)
            .overlay {
                if reduced { (scheme == .dark ? Color.black : Color.white).opacity(0.85) }
            }
            .frame(height: length)
            .mask {
                LinearGradient(stops: [
                    .init(color: .black.opacity(strength), location: 0),
                    .init(color: .black.opacity(strength), location: start),
                    .init(color: .black.opacity(0.87 * strength), location: start + span * 0.23),
                    .init(color: .black.opacity(0.50 * strength), location: start + span * 0.50),
                    .init(color: .black.opacity(0.13 * strength), location: start + span * 0.77),
                    .init(color: .clear, location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

@MainActor
private final class TopEdgeState: ObservableObject {
    @Published var strength: Double = 0
}

private struct EdgeLayer: View {
    @ObservedObject var state: TopEdgeState
    let barHeight: CGFloat

    var body: some View {
        if state.strength > 0 {
            GeometryReader { proxy in
                let outside = min(160, max(0, proxy.frame(in: .global).minY))
                let edge = max(outside, proxy.safeAreaInsets.top) + barHeight
                TopEdgeBlur(strength: state.strength, edge: edge)
                    .offset(y: -outside)
            }
            .allowsHitTesting(false)
        }
    }
}

/// A short entry ramp. Only the overlay observes changes in the first 24 points.
private struct LegacyScrollEdge: ViewModifier {
    let extraHeight: CGFloat
    @State private var state = TopEdgeState()

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Double.self) { geometry in
                let t = min(1, max(0, (geometry.contentOffset.y + geometry.contentInsets.top) / 24))
                return Double(t * t * (3 - 2 * t))
            } action: { _, value in
                state.strength = value
            }
            .safeAreaPadding(.top, extraHeight)
            .overlay { EdgeLayer(state: state, barHeight: extraHeight) }
    }
}

#if compiler(>=6.2)
/// A record can extend above its slot at rest. Do not treat this overflow as scrolled rows.
@available(iOS 26, *)
private struct ArtworkEdge: ViewModifier {
    @State private var scrolled = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 1
            } action: { _, value in scrolled = value }
            .scrollEdgeEffectHidden(!scrolled, for: .top)
    }
}
#endif

extension View {
    @ViewBuilder
    func navigationTopEdge(artworkInset: CGFloat? = nil) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            // The navigation bar contributes its own inset except on a full-bleed portrait.
            self.safeAreaPadding(.top, artworkInset ?? 0)
                .scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            modifier(LegacyScrollEdge(extraHeight: artworkInset ?? 0))
        }
        #else
        modifier(LegacyScrollEdge(extraHeight: artworkInset ?? 0))
        #endif
    }

    /// The system bar is the sole source of both the inset and the variable blur on iOS 26.
    @ViewBuilder
    func floatingTopBar<Bar: View>(height: CGFloat = 52, overArtwork: Bool = false, @ViewBuilder _ bar: () -> Bar) -> some View {
        let title = bar().frame(height: height)
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            let scroll = self.safeAreaBar(edge: .top, spacing: 0) { title }
                .scrollEdgeEffectStyle(.soft, for: .top)
            if overArtwork {
                scroll.modifier(ArtworkEdge())
            } else {
                scroll
            }
        } else {
            modifier(LegacyScrollEdge(extraHeight: height)).overlay(alignment: .top) { title }
        }
        #else
        modifier(LegacyScrollEdge(extraHeight: height)).overlay(alignment: .top) { title }
        #endif
    }
}
