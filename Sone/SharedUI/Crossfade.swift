import SwiftUI

/// Fades the new content in over the old one, which stays whole until it is covered. If both faded at the same time,
/// the ground would shine through in the middle and the change would look like a flash.
struct Crossfade<Value: Equatable, Content: View>: View {
    private struct Layer: Identifiable {
        let id: Int
        let value: Value
    }

    private let value: Value
    private let content: (Value) -> Content

    @State private var layers: [Layer]

    init(_ value: Value, @ViewBuilder content: @escaping (Value) -> Content) {
        self.value = value
        self.content = content
        _layers = State(initialValue: [Layer(id: 0, value: value)])
    }

    var body: some View {
        ZStack {
            ForEach(layers) { layer in
                content(layer.value)
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
        }
        .onChange(of: value) { _, newValue in
            let next = Layer(id: (layers.last?.id ?? 0) + 1, value: newValue)
            withAnimation(Motion.backdrop) {
                layers.append(next)
            } completion: {
                layers.removeAll { $0.id < next.id }
            }
        }
    }
}
