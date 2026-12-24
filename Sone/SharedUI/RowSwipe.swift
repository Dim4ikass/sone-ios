import SwiftUI

/// What a swipe over a row does.
struct RowAction {
    let title: String
    let symbolName: String
    let color: Color
    /// Takes something away, so it needs a real pull and not only a flick.
    var isDestructive = false
    let perform: () -> Void
}

/// Pulls a row to the side and acts when the finger is lifted. `.swipeActions` exists only for `List`.
/// Only for screens above the first one of a tab: there the same movement changes the tab.
private struct RowSwipe: ViewModifier {
    let right: RowAction?
    let farRight: RowAction?
    let left: RowAction?

    @State private var pull: CGFloat = 0
    @State private var live = LiveValue()
    @State private var doneCount = 0

    private static let nearDistance: CGFloat = 70
    private static let farDistance: CGFloat = 170
    /// A flick has to move the row at least this far.
    private static let flickDistance: CGFloat = 24
    /// From here on the row follows only reluctantly.
    private static let limit: CGFloat = 200

    /// What happens when the finger is lifted now.
    private var armed: (stage: Int, action: RowAction)? {
        if pull >= Self.farDistance, let farRight { return (2, farRight) }
        if pull >= Self.nearDistance, let right { return (1, right) }
        if pull <= -Self.nearDistance, let left { return (-1, left) }
        return nil
    }

    /// What happens when the finger is lifted at this speed. A short flick reaches the near action, a movement back
    /// calls everything off.
    private func chosen(velocity: CGFloat) -> RowAction? {
        let end = Motion.projected(pull, velocity: velocity)
        guard end * pull > 0 else { return nil }
        if let armed { return armed.action }
        guard abs(pull) >= Self.flickDistance, abs(end) >= Self.nearDistance else { return nil }
        guard let action = pull > 0 ? right : left, !action.isDestructive else { return nil }
        return action
    }

    func body(content: Content) -> some View {
        content
            .offset(x: pull)
            .reports(pull, to: live)
            .background(alignment: pull > 0 ? .leading : .trailing) { if pull != 0 { label } }
            .contentShape(Rectangle())
            .gesture(DirectionalPan(
                axis: .horizontal,
                isExclusive: true,
                canBegin: { value, view in
                    let isPossible = value.velocity.x > 0 ? right != nil : left != nil
                    // A row on its way back can be taken again in both directions.
                    guard isPossible || abs(live.value) > 1, view?.usesSidewaysTouches != true else { return false }
                    live.grab()
                    return true
                },
                onChange: { value in pull = resisted(live.grabbed + value.translation.x) },
                onEnd: { value in
                    let velocity = value?.velocity.x ?? 0
                    let action = value == nil ? nil : chosen(velocity: velocity)
                    withAnimation(Motion.release(velocity: velocity, distance: -pull)) { pull = 0 }
                    guard let action else { return }
                    doneCount += 1
                    action.perform()
                }
            ))
            .sensoryFeedback(.selection, trigger: armed?.stage) { _, new in new != nil }
            .sensoryFeedback(.impact(weight: .medium), trigger: doneCount)
            .accessibilityActions {
                if let right { Button(right.title, action: right.perform) }
                if let farRight { Button(farRight.title, action: farRight.perform) }
                if let left { Button(left.title, action: left.perform) }
            }
    }

    @ViewBuilder
    private var label: some View {
        if let action = armed?.action ?? (pull > 0 ? right : left) {
            let isArmed = armed != nil
            VStack(spacing: 2) {
                Image(systemName: action.symbolName).font(.system(size: 17, weight: .semibold))
                if isArmed {
                    Text(action.title)
                        .font(.caption2.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 4)
            .frame(width: max(0, abs(pull) - 8))
            .frame(maxHeight: .infinity)
            .background(action.color.opacity(isArmed ? 1 : 0.55), in: RoundedRectangle(cornerRadius: min(14, Metrics.cardRadius), style: .continuous))
            .clipped()
            .animation(Motion.snappy, value: armed?.stage)
            .accessibilityHidden(true)
        }
    }

    private func resisted(_ distance: CGFloat) -> CGFloat {
        guard distance > 0 ? right != nil : left != nil else { return 0 }
        let excess = max(0, abs(distance) - Self.limit)
        return (min(abs(distance), Self.limit) + excess * 0.2) * (distance < 0 ? -1 : 1)
    }
}

extension View {
    /// - Parameters:
    ///   - right: A short pull to the right.
    ///   - farRight: A long pull to the right.
    ///   - left: A pull to the left.
    func rowSwipe(right: RowAction? = nil, farRight: RowAction? = nil, left: RowAction? = nil) -> some View {
        modifier(RowSwipe(right: right, farRight: farRight, left: left))
    }
}
