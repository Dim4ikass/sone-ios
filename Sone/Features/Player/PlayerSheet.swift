import SwiftUI

/// Place of the full-screen player: a sheet that is moved as a whole. Only `PlayerLayer` changes it. The few views
/// that move observe it, so that the screens themselves are not built again with every step of the finger.
@MainActor
final class PlayerSheet: ObservableObject {
    /// How far the sheet is away from the open player, in its own heights: 0 is open, 1 lies below the display.
    @Published var closure: CGFloat = 1

    /// Where it can be seen, also in the middle of an animation.
    let live = LiveValue()
}

/// The numbers of the sheet, without any view.
enum SheetMotion {
    /// Radius of the upper corners as soon as the sheet has left the edge of the display.
    static let cornerRadius: CGFloat = 36
    /// Way on which the corners get round.
    private static let cornerDistance: CGFloat = 96
    /// The app behind the open player stays still at full size and only dims smoothly.
    static let backdropDim: CGFloat = 0.4

    private static let closingDistance: CGFloat = 110
    private static let closingProjection: CGFloat = 150
    /// A flick up means "stay", however far the sheet has been pulled.
    private static let openingVelocity: CGFloat = -300

    /// `offset` is the way in points from the open player.
    static func corner(at offset: CGFloat) -> CGFloat {
        cornerRadius * min(1, max(0, offset / cornerDistance))
    }

    static func dim(at closure: CGFloat) -> CGFloat {
        backdropDim * (1 - min(1, max(0, closure)))
    }

    /// Whether the player closes when the finger lets go.
    static func closes(offset: CGFloat, velocity: CGFloat) -> Bool {
        guard velocity > openingVelocity else { return false }
        return offset > closingDistance || Motion.projected(offset, velocity: velocity) > closingProjection
    }
}

/// Only this modifier and the dimming overlay observe the pan. In particular the gesture
/// recognizer and the view that hosts the player don't need updating with every drag sample.
struct MovingPlayer: ViewModifier {
    @ObservedObject var sheet: PlayerSheet
    let height: CGFloat
    let fades: Bool

    func body(content: Content) -> some View {
        content.modifier(SheetPlace(closure: sheet.closure, height: height, fades: fades, live: sheet.live))
    }
}

/// Moves the player. Offset and mask are all that changes, its layout is made once.
struct SheetPlace: ViewModifier, Animatable {
    private var closure: CGFloat
    private let height: CGFloat
    private let fades: Bool
    private let live: LiveValue

    /// - Parameter fades: For Reduce Motion the player stays where it is.
    init(closure: CGFloat, height: CGFloat, fades: Bool, live: LiveValue) {
        self.closure = closure
        self.height = height
        self.fades = fades
        self.live = live
    }

    var animatableData: CGFloat {
        get { closure }
        set { closure = newValue }
    }

    func body(content: Content) -> some View {
        // Record the actual interpolated position without a second animatable modifier.
        let _ = live.value = closure
        // The spring runs a little past its end, which must not leave a gap below the player.
        let offset = fades ? 0 : max(0, closure) * height
        let corner = SheetMotion.corner(at: offset)
        content
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: corner, topTrailingRadius: corner, style: .continuous))
            .offset(y: offset)
            .opacity(fades ? min(1, max(0, 1 - closure)) : 1)
    }
}

/// Dims the app behind the player while the sheet is open or moving, keeping the base layer full-bleed.
struct BehindPlayer: ViewModifier {
    let sheet: PlayerSheet

    func body(content: Content) -> some View {
        content.overlay { SheetDim(sheet: sheet) }
    }
}

private struct SheetDim: View {
    @ObservedObject var sheet: PlayerSheet

    var body: some View {
        Color.black
            .opacity(SheetMotion.dim(at: sheet.closure))
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}
