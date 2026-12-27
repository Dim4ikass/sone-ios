import SwiftUI

/// The two ends of the cover that flies between the mini player and the full-screen player. Views report where their
/// cover lies, `PlayerLayer` reports the state of the sheet. Nothing here changes with the steps of the finger.
@MainActor
final class PlayerHero: ObservableObject {
    static let shared = PlayerHero()

    /// The cover of the full-screen player. The frame is measured from the upper left corner of the sheet.
    struct Target: Equatable {
        var frame: CGRect
        var radius: CGFloat
    }

    struct Route {
        let source: CGRect
        let target: Target
        /// Way of the sheet between closed and open.
        let travel: CGFloat
    }

    @Published private(set) var source: CGRect?
    @Published private(set) var target: Target?
    @Published private(set) var isMounted = false
    /// The player was just built and is on its way up. Its own cover stays hidden until it has arrived.
    @Published private(set) var isArriving = false
    @Published private var isAllowed = false
    @Published private var height: CGFloat = 1

    /// Mini players that can be seen, the newest last.
    private var sources: [(id: UUID, frame: CGRect)] = []

    /// Nil when one of the ends is missing. Then the player moves as a plain sheet and both covers stay as they are.
    var route: Route? {
        guard isMounted, isAllowed, let source, let target, target.frame.width > source.width,
              target.frame.midY > 0, target.frame.midY < height else { return nil }
        return Route(source: source, target: target, travel: height)
    }

    func setMounted(_ mounted: Bool) {
        if isMounted != mounted { isMounted = mounted }
    }

    func setArriving(_ arriving: Bool) {
        if isArriving != arriving { isArriving = arriving }
    }

    /// Not with Reduce Motion, and not while the player shows a station.
    func setAllowed(_ allowed: Bool) {
        if isAllowed != allowed { isAllowed = allowed }
    }

    func setHeight(_ newHeight: CGFloat) {
        if height != newHeight { height = newHeight }
    }

    // MARK: - Ends

    func setSource(_ frame: CGRect, id: UUID) {
        if let index = sources.firstIndex(where: { $0.id == id }) {
            sources[index].frame = frame
        } else {
            sources.append((id: id, frame: frame))
        }
        publishSource()
    }

    func removeSource(_ id: UUID) {
        sources.removeAll { $0.id == id }
        publishSource()
    }

    /// Measured inside the moving sheet, so its translation cannot trigger fresh layout every frame.
    func setArtwork(_ frame: CGRect, radius: CGFloat) {
        if let old = target, old.radius == radius,
           abs(old.frame.minX - frame.minX) < 0.5, abs(old.frame.minY - frame.minY) < 0.5,
           abs(old.frame.width - frame.width) < 0.5 { return }
        target = Target(frame: frame, radius: radius)
    }

    private func publishSource() {
        let frame = sources.last?.frame
        if source != frame { source = frame }
    }
}
