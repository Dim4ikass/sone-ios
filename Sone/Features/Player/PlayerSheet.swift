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
    /// The app behind the open player stays still at full size and only dims smoothly.
    static let backdropDim: CGFloat = 0.4

    private static let closingDistance: CGFloat = 110
    private static let closingProjection: CGFloat = 150
    /// A flick up means "stay", however far the sheet has been pulled.
    private static let openingVelocity: CGFloat = -300

    /// Only round the exposed edge. The lower corners stay below the viewport.
    static func cornerRadius(offset: CGFloat) -> CGFloat { min(24, max(0, offset)) }

    /// Keep a full-bleed rectangle throughout the gesture, including spring overshoot.
    static func translation(_ closure: CGFloat, height: CGFloat) -> CGFloat {
        min(1, max(0, closure)) * height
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

/// One translation for the backdrop, header and body, with no animated clipping mask.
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
        let offset = fades ? 0 : SheetMotion.translation(closure, height: height)
        content
            .clipShape(RoundedRectangle(cornerRadius: SheetMotion.cornerRadius(offset: offset), style: .continuous))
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
