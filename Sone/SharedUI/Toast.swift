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
        let feedback: Bool

        static func == (lhs: Toast, rhs: Toast) -> Bool { lhs.id == rhs.id }
    }

    @Published private(set) var toast: Toast?

    private var hiding: Task<Void, Never>?

    /// Long enough to read it, short enough not to be in the way.
    private static func duration(of text: String, hasAction: Bool) -> Duration {
        if text.count > 60 { return .seconds(6) }
        return hasAction ? .seconds(5) : .seconds(3)
    }

    func show(_ text: String, symbolName: String = "checkmark.circle.fill", action: Action? = nil, feedback: Bool = true) {
        toast = Toast(text: text, symbolName: symbolName, action: action, feedback: feedback)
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
                    .transition(reduceMotion ? .opacity : .offset(y: -10).combined(with: .opacity))
            }
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(Motion.overlay(reduced: reduceMotion), value: center.toast)
        .sensoryFeedback(.success, trigger: center.toast) { _, toast in toast?.feedback == true }
    }
}

private struct ToastCapsule: View {
    @State private var pull: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var live = LiveValue()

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
                        .frame(minHeight: Metrics.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable(haptic: true))
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, toast.action == nil ? 20 : 10)
        .frame(minHeight: 48)
        .glassSurface(in: ControlShape(), isDense: true)
        .contentShape(ControlShape())
        .offset(y: reduced ? 0 : pull)
        .opacity(reduced ? max(0, min(1, 1 + pull / 48)) : 1)
        .reports(pull, to: live)
        .gesture(DirectionalPan(
            axis: .vertical,
            canBegin: { _, _ in live.grab(); return true },
            onChange: { value in
                let distance = live.grabbed + value.translation.y
                pull = min(0, distance)
            },
            onEnd: { value in
                let velocity = value?.velocity.y ?? 0
                if value != nil && Motion.projected(pull, velocity: velocity) < -36 {
                    onHide()
                } else {
                    withAnimation(Motion.overlayRelease(velocity: velocity, distance: -pull, reduced: reduced)) { pull = 0 }
                }
            }
        ))
        .accessibilityElement(children: toast.action == nil ? .combine : .contain)
    }
}
