import SwiftUI

/// Short messages that need no answer. They appear above everything except the sheets of the system.
@MainActor
final class ToastCenter: ObservableObject {
    struct Toast: Equatable {
        let id = UUID()
        let text: String
        let symbolName: String
    }

    @Published private(set) var toast: Toast?

    private var hiding: Task<Void, Never>?

    /// Long enough to read it, short enough not to be in the way.
    private static func duration(of text: String) -> Duration { text.count > 60 ? .seconds(6) : .seconds(3) }

    func show(_ text: String, symbolName: String = "checkmark.circle.fill") {
        toast = Toast(text: text, symbolName: symbolName)
        UIAccessibility.post(notification: .announcement, argument: text)
        hiding?.cancel()
        hiding = Task { [weak self] in
            try? await Task.sleep(for: Self.duration(of: text))
            if !Task.isCancelled { self?.toast = nil }
        }
    }

    func hide() {
        hiding?.cancel()
        toast = nil
    }
}

/// Lets the current message slide in from the top. A tap or a flick upwards sends it away.
struct ToastLayer: View {
    @EnvironmentObject private var center: ToastCenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            if let toast = center.toast {
                ToastCapsule(toast: toast) { center.hide() }
                    .id(toast.id)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(Motion.smooth, value: center.toast)
        .sensoryFeedback(.success, trigger: center.toast) { _, toast in toast != nil }
    }
}

private struct ToastCapsule: View {
    @State private var pull: CGFloat = 0

    private let toast: ToastCenter.Toast
    private let onHide: () -> Void

    init(toast: ToastCenter.Toast, onHide: @escaping () -> Void) {
        self.toast = toast
        self.onHide = onHide
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: toast.symbolName)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.tint)
            Text(toast.text)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .lineLimit(4)
                .minimumScaleFactor(0.85)
        }
        .padding(.leading, 14)
        .padding(.trailing, 20)
        .frame(minHeight: 48)
        .glassSurface(in: ControlShape(), isDense: true)
        .contentShape(ControlShape())
        .offset(y: pull)
        .onTapGesture(perform: onHide)
        .gesture(
            DragGesture(minimumDistance: 6)
                .onChanged { value in
                    let distance = value.translation.height
                    // It only leads upwards. Downwards it gives way a little.
                    pull = distance < 0 ? distance : distance * 0.15
                }
                .onEnded { value in
                    if value.predictedEndTranslation.height < -36 { onHide() } else { withAnimation(Motion.bouncy) { pull = 0 } }
                }
        )
        .accessibilityElement(children: .combine)
    }
}
