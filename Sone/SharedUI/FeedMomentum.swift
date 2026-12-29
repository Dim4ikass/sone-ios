import SwiftUI
import UIKit

/// Place inside a vertical ScrollView's content, outside all horizontal carousels.
/// UIKit still owns drag tracking, rebound, VoiceOver and programmatic scrolling.
struct FeedMomentum: UIViewRepresentable {
    final class Marker: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            var ancestor = superview
            while let view = ancestor {
                if let scroll = view as? UIScrollView {
                    scroll.decelerationRate = UIScrollView.DecelerationRate(rawValue: 0.9968)
                    return
                }
                ancestor = view.superview
            }
        }
    }

    func makeUIView(context: Context) -> Marker {
        let marker = Marker(frame: .zero)
        marker.isUserInteractionEnabled = false
        return marker
    }

    func updateUIView(_ uiView: Marker, context: Context) {}
}
