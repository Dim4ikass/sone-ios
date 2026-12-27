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

    /// Whether the large name on the portrait has gone below the navigation bar.
    /// - Parameter height: Height of the portrait, the name stands close to its lower edge.
    nonisolated static func passesName(_ distance: CGFloat, height: CGFloat) -> Bool {
        distance > height * 0.925 - 44
    }
}

/// The pictures of the portrait follow the page a little more slowly than the text.
struct ArtistParallax: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject var scroll: ArtistScroll

    func body(content: Content) -> some View {
        content.offset(y: reduced ? 0 : max(0, scroll.distance) * 0.3)
    }
}

/// While the page is pulled down, the portrait grows upwards, so that nothing shows above it. This fills a gap and
/// follows the finger, so it stays with reduced motion too.
struct ArtistStretch: ViewModifier {
    @ObservedObject var scroll: ArtistScroll
    let height: CGFloat

    func body(content: Content) -> some View {
        content.scaleEffect(1 + max(0, -scroll.distance) / max(1, height), anchor: .bottom)
    }
}
