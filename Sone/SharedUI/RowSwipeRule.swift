import Foundation

/// When a movement over a row is a swipe and what it does. Apart from `RowSwipe`, so that it can be tested.
struct RowSwipeRule {
    enum Stage {
        case left, right, farRight
    }

    /// The actions that the row has.
    var stages: Set<Stage> = []
    /// Those that take something away: they need a real pull and not only a flick.
    var destructive: Set<Stage> = []

    /// Belongs to the swipe back of the system and to the menu.
    static let edge: CGFloat = 28
    /// So much further to the side than up or down. Everything else scrolls the list.
    static let slope: CGFloat = 1.4
    /// The row rests until the finger has come this far.
    static let slack: CGFloat = 12
    static let nearDistance: CGFloat = 70
    static let farDistance: CGFloat = 170
    /// A flick has to move the row at least this far.
    static let flickDistance: CGFloat = 24
    /// From here on the row follows only reluctantly.
    static let limit: CGFloat = 200

    /// - Parameters:
    ///   - x: Where the finger went down on the screen.
    ///   - way: How far it has come since. Its speed will do as well.
    ///   - isCaught: The row is still on its way back and can be taken again in every direction.
    func begins(at x: CGFloat, moving way: CGPoint, isCaught: Bool = false) -> Bool {
        guard x >= Self.edge else { return false }
        if isCaught { return true }
        return abs(way.x) > abs(way.y) * Self.slope && isPossible(way.x)
    }

    /// How far the row lies to the side. Without a jump at the end of the slack.
    func pull(for distance: CGFloat, isCaught: Bool = false) -> CGFloat {
        let way = max(0, abs(distance) - (isCaught ? 0 : Self.slack))
        guard way > 0, isPossible(distance) else { return 0 }
        return (min(way, Self.limit) + max(0, way - Self.limit) * 0.2) * (distance < 0 ? -1 : 1)
    }

    /// What happens when the finger is lifted here and stands still.
    func armed(at pull: CGFloat) -> Stage? {
        if pull >= Self.farDistance, stages.contains(.farRight) { return .farRight }
        if pull >= Self.nearDistance, stages.contains(.right) { return .right }
        if pull <= -Self.nearDistance, stages.contains(.left) { return .left }
        return nil
    }

    /// What happens when the finger is lifted at this speed. A short flick reaches the near action, a movement back calls
    /// everything off.
    func chosen(at pull: CGFloat, velocity: CGFloat) -> Stage? {
        let end = Motion.projected(pull, velocity: velocity)
        guard end * pull > 0 else { return nil }
        if let armed = armed(at: pull) { return armed }
        let near: Stage = pull > 0 ? .right : .left
        guard abs(pull) >= Self.flickDistance, abs(end) >= Self.nearDistance, stages.contains(near),
              !destructive.contains(near) else { return nil }
        return near
    }

    private func isPossible(_ side: CGFloat) -> Bool { stages.contains(side > 0 ? .right : .left) }
}
