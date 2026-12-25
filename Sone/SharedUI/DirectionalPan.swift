import SwiftUI

/// What the finger does during a `DirectionalPan`.
struct PanValue: Equatable {
    /// Where it went down, in the space of the view.
    let start: CGPoint
    /// The same on the screen, to tell a movement that begins at its edge.
    let screenStart: CGPoint
    let translation: CGPoint
    let velocity: CGPoint

    var location: CGPoint { CGPoint(x: start.x + translation.x, y: start.y + translation.y) }
}

/// A drag that decides at its very beginning whether it is meant. SwiftUI's `DragGesture` cannot do that: it takes
/// the touch from the scroll views around it, or loses it to them.
struct DirectionalPan: UIGestureRecognizerRepresentable {
    enum Axis {
        case horizontal, vertical
    }

    let axis: Axis
    /// Scroll views and the swipe back wait until this one has declined.
    var isExclusive = false
    /// Gets the view under the finger as well, to leave the touch to a carousel or a slider.
    var canBegin: (PanValue, UIView?) -> Bool = { _, _ in true }
    let onChange: (PanValue) -> Void
    /// Nil when the system took the finger away.
    let onEnd: (PanValue?) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator(pan: self, converter: converter)
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.pan = self
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: onChange(context.coordinator.value(of: recognizer))
        case .ended: onEnd(context.coordinator.value(of: recognizer))
        case .cancelled, .failed: onEnd(nil)
        default: break
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var pan: DirectionalPan
        private let converter: CoordinateSpaceConverter
        private weak var touchedView: UIView?

        init(pan: DirectionalPan, converter: CoordinateSpaceConverter) {
            self.pan = pan
            self.converter = converter
        }

        func value(of recognizer: UIPanGestureRecognizer) -> PanValue {
            let location = converter.localLocation
            // Measured on the screen, because the view may move along with the finger.
            let translation = recognizer.translation(in: nil)
            let place = recognizer.location(in: nil)
            return PanValue(
                start: CGPoint(x: location.x - translation.x, y: location.y - translation.y),
                screenStart: CGPoint(x: place.x - translation.x, y: place.y - translation.y),
                translation: translation,
                velocity: recognizer.velocity(in: nil)
            )
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            touchedView = touch.view
            return true
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let recognizer = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = recognizer.velocity(in: nil)
            let isAlong = abs(velocity.x) > abs(velocity.y)
            guard isAlong == (pan.axis == .horizontal) else { return false }
            return pan.canBegin(value(of: recognizer), touchedView)
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // The edge of the screen always leads back.
            pan.isExclusive && otherGestureRecognizer is UIPanGestureRecognizer
                && !(otherGestureRecognizer is UIScreenEdgePanGestureRecognizer)
        }
    }
}

extension UIView {
    /// The view itself and everything it lies in.
    private var ancestry: UnfoldFirstSequence<UIView> { sequence(first: self) { $0.superview } }

    /// Something here needs sideways movements for itself: a carousel, a slider, a text field.
    var usesSidewaysTouches: Bool {
        ancestry.contains { view in
            if let scrollView = view as? UIScrollView { return scrollView.contentSize.width > scrollView.bounds.width + 1 }
            return view is UIControl
        }
    }

    /// A pull down does not scroll here, because the content already shows its beginning.
    var isScrolledToTop: Bool {
        ancestry.allSatisfy { view in
            guard let scrollView = view as? UIScrollView else { return true }
            return scrollView.contentOffset.y <= 1 - scrollView.adjustedContentInset.top
        }
    }
}
