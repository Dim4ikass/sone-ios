import SwiftUI

/// The value of an animation that is on the screen right now, for a finger that takes hold in the middle of it.
/// The state itself already holds the end of the animation at that moment.
@MainActor
final class LiveValue {
    var value: CGFloat = 0
    /// Where the movement was when the finger took it.
    private(set) var grabbed: CGFloat = 0

    func grab() { grabbed = value }
}

/// Is interpolated together with everything else that changes in the same animation, and writes down every step.
private struct LiveReport: ViewModifier, Animatable {
    private var value: CGFloat
    private let live: LiveValue?

    init(value: CGFloat, live: LiveValue?) {
        self.value = value
        self.live = live
    }

    var animatableData: CGFloat {
        get { value }
        set { value = newValue }
    }

    func body(content: Content) -> some View {
        let _ = live?.value = value
        content
    }
}

extension View {
    /// Keeps `live` at the value that can be seen. Nil reports nothing.
    func reports(_ value: CGFloat, to live: LiveValue?) -> some View { modifier(LiveReport(value: value, live: live)) }
}
