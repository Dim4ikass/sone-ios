import SwiftUI

/// Fades the new content in over the old one, which stays whole until it is covered. If both faded at the same time,
/// the ground would shine through in the middle and the change would look like a flash.
///
/// There are never more than two layers. What comes during a fade waits for its end, and only the newest is shown then.
struct Crossfade<Value: Equatable, Content: View>: View {
    private struct Layer: Identifiable {
        let id: Int
        let value: Value
    }

    private let value: Value
    private let animation: (Value) -> Animation?
    private let content: (Value) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var layers: [Layer]
    /// What has to be on top in the end.
    @State private var target: Value

    /// - Parameter animation: For the way to the given value. Nil shows it at once.
    init(
        _ value: Value, animation: @escaping (Value) -> Animation? = { _ in Motion.backdrop },
        @ViewBuilder content: @escaping (Value) -> Content
    ) {
        self.value = value
        self.animation = animation
        self.content = content
        _layers = State(initialValue: [Layer(id: 0, value: value)])
        _target = State(initialValue: value)
    }

    var body: some View {
        ZStack {
            ForEach(layers) { layer in
                content(layer.value)
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
        }
        .onChange(of: value) { _, newValue in
            target = newValue
            if layers.count == 1 { fade() }
        }
    }

    private func fade() {
        let next = Layer(id: (layers.last?.id ?? 0) + 1, value: target)
        withAnimation(reduced ? nil : animation(target)) {
            layers.append(next)
        } completion: {
            layers.removeAll { $0.id < next.id }
            if target != next.value { fade() }
        }
    }
}
