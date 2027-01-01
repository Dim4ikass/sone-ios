import Combine
import SwiftUI

/// How far the page of an artist is scrolled. The screen keeps it without observing it, so that a scroll only moves
/// the picture and does not build the page again.
@MainActor
final class ArtistScroll: ObservableObject {
    @Published private(set) var distance: CGFloat = 0

    func show(_ distance: CGFloat) {
        if self.distance != distance { self.distance = distance }
    }
}

/// The pictures of the portrait follow the page a little more slowly than the text.
struct ArtistParallax: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject var scroll: ArtistScroll

    func body(content: Content) -> some View {
        // Keep the moving crop inside the portrait even when scrolling back to the top.
        content.offset(y: reduced ? 0 : min(6, max(0, scroll.distance) * 0.08))
    }
}

/// Anchor the photo to its caption during a short pull.
struct ArtistStretch: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject var scroll: ArtistScroll
    let height: CGFloat

    func body(content: Content) -> some View {
        let growth = min(0.06, max(0, -scroll.distance) / max(1, height) * 0.12)
        content.scaleEffect(reduced ? 1 : 1 + growth, anchor: .bottom)
    }
}
