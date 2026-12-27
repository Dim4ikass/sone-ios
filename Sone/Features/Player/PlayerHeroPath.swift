import SwiftUI

/// The way of the flying cover, without any view. `closure` is that of the sheet: 0 is open, 1 is closed.
enum PlayerHeroPath {
    /// Up to here the cover of the player and the flying one lie on each other, so one can give way to the other.
    static let handoff: CGFloat = 0.06

    static func frame(from mini: CGRect, to full: CGRect, closure: CGFloat, travel: CGFloat) -> CGRect {
        let part = clamped(closure)
        let eased = smooth(part)
        let side = full.width + (mini.width - full.width) * eased
        let x = full.midX + (mini.midX - full.midX) * eased
        // Leaves the open player at the speed of the sheet and lands softly on the mini player. With a slope of at
        // most three times the way it never runs past the end.
        let way = mini.midY - full.midY
        let slope = min(travel, max(0, 3 * way))
        let y = full.midY + way * eased + slope * part * (1 - part) * (1 - part)
        return CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side)
    }

    static func radius(from mini: CGFloat, to full: CGFloat, closure: CGFloat) -> CGFloat {
        full + (mini - full) * smooth(clamped(closure))
    }

    /// Opacity of the flying cover close to the open player.
    static func opacity(at closure: CGFloat) -> CGFloat {
        smooth(clamped(closure / handoff))
    }

    static func smooth(_ part: CGFloat) -> CGFloat {
        part * part * (3 - 2 * part)
    }

    private static func clamped(_ part: CGFloat) -> CGFloat {
        min(1, max(0, part))
    }
}
