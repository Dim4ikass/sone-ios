import SwiftUI

enum Metrics {
    static let margin: CGFloat = 16
    static let gap: CGFloat = 12
    static let sectionSpacing: CGFloat = 28
    /// Inside of a card that holds a whole section, see `sectionCard`.
    static let cardPadding: CGFloat = 14

    // Corners belong to the design. Never keep one of them in a `static let`, it would not follow a change.
    static var panelRadius: CGFloat { ActiveDesign.tokens.panelRadius }
    static var cardRadius: CGFloat { ActiveDesign.tokens.cardRadius }
    static var coverRadius: CGFloat { ActiveDesign.tokens.coverRadius }
    /// Small covers in rows.
    static var rowRadius: CGFloat { ActiveDesign.tokens.rowRadius }

    /// Smallest comfortable touch target.
    static let touchTarget: CGFloat = 44

    /// Corner radius of something that lies in a rounded surface: both curves then have the same center.
    static func innerRadius(of outer: CGFloat, padding: CGFloat) -> CGFloat {
        max(min(4, outer), outer - padding)
    }

    /// Most of a play triangle lies on its left side. In a round button it has to move to the right by this much.
    static func playShift(_ iconSize: CGFloat) -> CGFloat { min(2, max(1.5, iconSize * 0.06)) }
}

/// The springs of the whole app. All of them can be interrupted at any moment.
enum Motion {
    /// Answers to a tap: tabs, buttons, switches.
    static let snappy = Animation.spring(response: 0.3, dampingFraction: 0.86)
    static let tab = Animation.spring(response: 0.25, dampingFraction: 1)
    static let tabPress = Animation.easeOut(duration: 0.08)
    /// Small overlays settle quickly. Reduce Motion keeps just a short dissolve.
    static func overlay(reduced: Bool) -> Animation {
        reduced ? .easeOut(duration: 0.13) : .spring(response: 0.28, dampingFraction: 1)
    }
    static func overlayRelease(velocity: CGFloat, distance: CGFloat, reduced: Bool) -> Animation {
        reduced ? overlay(reduced: true) : release(velocity: velocity, distance: distance, duration: 0.28)
    }
    /// Large surfaces such as panels and covers, without overshoot.
    static let smooth = Animation.spring(response: 0.42, dampingFraction: 1)
    /// Both player shells settle at the same pace, including a change of direction.
    private static let sheetResponse = 0.27
    static let sheet = Animation.spring(response: sheetResponse, dampingFraction: 1)
    static let playerColor = Animation.easeOut(duration: 0.26)
    /// A button of the player that gives way below the finger. A finger on glass carries no momentum, so nothing swings.
    static let press = Animation.spring(response: 0.26, dampingFraction: 1)
    /// Things that were set in motion by hand: a dropped row, a like.
    static let bouncy = Animation.spring(response: 0.42, dampingFraction: 0.74)
    /// Pictures that arrive late.
    static let reveal = Animation.easeOut(duration: 0.25)
    /// A cover from the disk or the internet. One that is in memory is there at once.
    static let cover = Animation.easeOut(duration: 0.2)
    /// Slower than everything else, because the whole screen changes its color.
    static let backdrop = Animation.easeInOut(duration: 0.55)
    static let lyrics = Animation.spring(response: 0.6, dampingFraction: 1)

    /// Goes on at the speed of the finger. `distance` is the way that is left, in the direction of `velocity`.
    static func release(
        velocity: CGFloat, distance: CGFloat, duration: TimeInterval = 0.42, bounce: Double = 0
    ) -> Animation {
        let relative = abs(distance) > 1 ? max(-8, min(12, velocity / distance)) : 0
        return .interpolatingSpring(duration: duration, bounce: bounce, initialVelocity: relative)
    }

    /// `sheet` for a finger that lets go: keep the release velocity without bouncing against the screen edge.
    static func sheetRelease(velocity: CGFloat, distance: CGFloat) -> Animation {
        release(velocity: velocity, distance: distance, duration: sheetResponse)
    }

    /// Where a movement would come to rest. A short flick counts as much as a long pull.
    static func projected(_ distance: CGFloat, velocity: CGFloat) -> CGFloat {
        distance + velocity * 0.25
    }
}
