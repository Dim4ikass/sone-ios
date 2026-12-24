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

enum Motion {
    /// Default spring without overshoot.
    static let standard = Animation.spring(response: 0.38, dampingFraction: 1)
    static let press = Animation.spring(response: 0.25, dampingFraction: 0.9)
    static let crossfade = Animation.easeInOut(duration: 0.45)
}
