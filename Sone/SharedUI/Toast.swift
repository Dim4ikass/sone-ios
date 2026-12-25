import SwiftUI

/// Short messages that need no answer, or offer a single quick undo action. They appear above everything except system sheets.
@MainActor
final class ToastCenter: ObservableObject {
    struct Action {
        let title: String
        let perform: @MainActor () -> Void
    }

    struct Toast: Equatable {
        let id = UUID()
        let text: String
        let symbolName: String
        let action: Action?

        static func == (lhs: Toast, rhs: Toast) -> Bool { lhs.id == rhs.id }
    }

    @Published private(set) var toast: Toast?

    private var hiding: Task<Void, Never>?

    /// Long enough to read it, short enough not to be in the way.
    private static func duration(of text: String, hasAction: Bool) -> Duration {
        if text.count > 60 { return .seconds(6) }
        return hasAction ? .seconds(5) : .seconds(3)
    }

    func show(_ text: String, symbolName: String = "checkmark.circle.fill", action: Action? = nil) {
        toast = Toast(text: text, symbolName: symbolName, action: action)
        UIAccessibility.post(notification: .announcement, argument: text)
        hiding?.cancel()
        hiding = Task { [weak self] in
            try? await Task.sleep(for: Self.duration(of: text, hasAction: action != nil))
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
            .contentShape(Rectangle())
            .onTapGesture(perform: onHide)

            if let action = toast.action {
                Button {
                    onHide()
                    action.perform()
                } label: {
                    Text(action.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tint)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 34)
                        .insetSurface(in: ControlShape())
                        .contentShape(ControlShape())
                }
                .buttonStyle(.pressable(haptic: true))
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, toast.action == nil ? 20 : 10)
        .frame(minHeight: 48)
        .glassSurface(in: ControlShape(), isDense: true)
        .contentShape(ControlShape())
        .offset(y: pull)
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
        .accessibilityElement(children: toast.action == nil ? .combine : .contain)
    }
}
