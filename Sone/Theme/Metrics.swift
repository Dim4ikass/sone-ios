import SwiftUI

enum Metrics {
    static let margin: CGFloat = 16
    static let gap: CGFloat = 12
    static let sectionSpacing: CGFloat = 28

    static let panelRadius: CGFloat = 24
    static let cardRadius: CGFloat = 16
    static let coverRadius: CGFloat = 14

    /// Smallest comfortable touch target.
    static let touchTarget: CGFloat = 44
}

/// The springs of the whole app. All of them can be interrupted at any moment.
enum Motion {
    /// Answers to a tap: tabs, buttons, switches.
    static let snappy = Animation.spring(response: 0.3, dampingFraction: 0.86)
    /// Large surfaces such as panels and covers, without overshoot.
    static let smooth = Animation.spring(response: 0.42, dampingFraction: 1)
    /// Things that were set in motion by hand: a dropped row, a like.
    static let bouncy = Animation.spring(response: 0.42, dampingFraction: 0.74)
    /// Pictures that arrive late.
    static let reveal = Animation.easeOut(duration: 0.25)
    /// Slower than everything else, because the whole screen changes its color.
    static let backdrop = Animation.easeInOut(duration: 0.9)
    static let lyrics = Animation.spring(response: 0.6, dampingFraction: 1)
}
