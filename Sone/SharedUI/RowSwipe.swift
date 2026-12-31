import SwiftUI

/// What a swipe over a row does.
struct RowAction {
    let title: String
    let symbolName: String
    let color: Color
    /// Takes something away, so it needs a real pull and not only a flick.
    var isDestructive = false
    /// A favorite has a single light confirmation on release, even if an undo toast follows.
    var isFavoriteAction = false
    let perform: () -> Void
}

/// Pulls a row to the side and acts when the finger is lifted. `.swipeActions` exists only for `List`. On the first screen of
/// a tab the row takes the movement from the pages, which can still be turned everywhere else.
private struct RowSwipe: ViewModifier {
    let right: RowAction?
    let farRight: RowAction?
    let left: RowAction?

    @State private var pull: CGFloat = 0
    @State private var live = LiveValue()
    @State private var isCaught = false
    @State private var doneCount = 0
    @State private var likes = 0

    private var actions: [RowSwipeRule.Stage: RowAction] {
        var actions: [RowSwipeRule.Stage: RowAction] = [:]
        actions[.right] = right
        actions[.farRight] = farRight
        actions[.left] = left
        return actions
    }

    private var rule: RowSwipeRule {
        let actions = actions
        return RowSwipeRule(stages: Set(actions.keys), destructive: Set(actions.filter(\.value.isDestructive).keys))
    }

    func body(content: Content) -> some View {
        let armed = rule.armed(at: pull)
        content
            .offset(x: pull)
            .reports(pull, to: live)
            .background(alignment: pull > 0 ? .leading : .trailing) { if pull != 0 { label } }
            .contentShape(Rectangle())
            .gesture(DirectionalPan(
                axis: .horizontal,
                isExclusive: true,
                canBegin: { value, view in
                    let isMoving = abs(live.value) > 1
                    // Not every system tells the way before the gesture has begun. The speed has the same direction.
                    let way = value.translation == .zero ? value.velocity : value.translation
                    guard rule.begins(at: value.screenStart.x, moving: way, isCaught: isMoving),
                          view?.usesSidewaysTouches != true else { return false }
                    live.grab()
                    isCaught = isMoving
                    return true
                },
                onChange: { value in
                    pull = rule.pull(for: live.grabbed + value.translation.x, isCaught: isCaught)
                },
                onEnd: { value in
                    let velocity = value?.velocity.x ?? 0
                    let stage = value == nil ? nil : rule.chosen(at: pull, velocity: velocity)
                    withAnimation(Motion.release(velocity: velocity, distance: -pull)) { pull = 0 }
                    guard let action = stage.flatMap({ actions[$0] }) else { return }
                    if action.isFavoriteAction { likes += 1 } else { doneCount += 1 }
                    action.perform()
                }
            ))
            .sensoryFeedback(.selection, trigger: armed) { _, new in
                guard let new else { return false }
                return actions[new]?.isFavoriteAction == false
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: doneCount)
            .playbackFeedback(trigger: likes)
            .accessibilityActions {
                if let right { Button(right.title, action: right.perform) }
                if let farRight { Button(farRight.title, action: farRight.perform) }
                if let left { Button(left.title, action: left.perform) }
            }
    }

    @ViewBuilder
    private var label: some View {
        let armed = rule.armed(at: pull)
        if let action = armed.flatMap({ actions[$0] }) ?? (pull > 0 ? right : left) {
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
            .animation(Motion.snappy, value: armed)
            .accessibilityHidden(true)
        }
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
