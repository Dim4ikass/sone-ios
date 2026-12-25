import SwiftUI

/// The full-screen player above everything else. A pull down moves it together with the finger, all the way into the
/// mini player, and at any moment back again.
struct PlayerLayer: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var dock: PlayerDock

    /// 0 is the mini player, 1 the whole screen.
    @State private var progress: CGFloat = 0
    /// Where the running animation ends.
    @State private var target: CGFloat = 0
    @State private var isMounted = false
    /// While it moves, one cover flies between both players and theirs are hidden.
    @State private var isMoving = false
    @State private var generation = 0
    /// Progress at the moment in which the finger took the player.
    @State private var grabbed: CGFloat?
    @State private var live = LiveValue()
    @State private var cover = CGRect.zero

    init(dock: PlayerDock) {
        self.dock = dock
    }

    var body: some View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            let size = CGSize(
                width: geometry.size.width + insets.leading + insets.trailing,
                height: geometry.size.height + insets.top + insets.bottom
            )
            let mini = miniFrame(in: size)
            PlayerCard(
                progress: progress,
                size: size,
                mini: mini,
                cover: cover,
                coverScale: (radio.station == nil ? audio.isActive : radio.isActive) ? 1 : PlayerScreen.pausedScale,
                isMounted: isMounted,
                isFlying: isFlying,
                track: audio.currentTrack,
                station: radio.station,
                onFrame: { [live] in live.value = $0 }
            ) {
                if isMounted {
                    if let station = radio.station {
                        RadioPlayerScreen(station: station, insets: insets, isCoverHidden: isFlying) { cover = $0 }
                            .transition(.identity)
                    } else {
                        PlayerScreen(insets: insets, isCoverHidden: isFlying) { cover = $0 }
                            .transition(.identity)
                    }
                }
            }
            .ignoresSafeArea()
            .gesture(DirectionalPan(
                axis: .vertical,
                isExclusive: true,
                canBegin: { value, view in
                    isMounted && value.velocity.y > 0 && view?.isScrolledToTop != false
                },
                onChange: { drag($0, height: mini.minY) },
                onEnd: { release($0, height: mini.minY) }
            ))
        }
        .allowsHitTesting(isMounted)
        .accessibilityHidden(!router.isPlayerPresented)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { router.isPlayerPresented = false }
        .onChange(of: router.isPlayerPresented) { _, isPresented in
            let newTarget: CGFloat = isPresented ? 1 : 0
            if newTarget != target { settle(at: newTarget, Motion.morph) }
        }
    }

    /// With Reduce Motion the player only fades, and both covers stay where they are.
    private var isFlying: Bool { isMoving && !reduceMotion }

    /// Before the first layout it is a guess, and nobody will see it.
    private func miniFrame(in size: CGSize) -> CGRect {
        let frame = router.menuRoot == nil ? dock.tabFrame : dock.menuFrame
        guard frame.width > 0 else {
            return CGRect(x: Metrics.gap, y: size.height - 160, width: size.width - 2 * Metrics.gap, height: 60)
        }
        return frame
    }

    // MARK: - Movement

    private func drag(_ value: PanValue, height: CGFloat) {
        let start = grabbed ?? live.value
        if grabbed == nil {
            grabbed = start
            generation += 1
            setMoving(true)
        }
        // The upper edge of the player stays at the finger.
        progress = min(1, max(0, start - value.translation.y / max(1, height)))
    }

    private func release(_ value: PanValue?, height: CGFloat) {
        guard grabbed != nil else { return }
        grabbed = nil
        let velocity = value?.velocity.y ?? 0
        let pulled = (1 - progress) * height
        let isClosed = value != nil && Motion.projected(pulled, velocity: velocity) > height * 0.35
        settle(
            at: isClosed ? 0 : 1,
            Motion.morphRelease(velocity: velocity, distance: isClosed ? height - pulled : -pulled)
        )
    }

    private func settle(at newTarget: CGFloat, _ animation: Animation) {
        generation += 1
        let current = generation
        target = newTarget
        isMounted = true
        setMoving(true)
        if newTarget == 1 { UIApplication.shared.endEditing() }
        withAnimation(animation) {
            progress = newTarget
        } completion: {
            guard generation == current else { return }
            setMoving(false)
            if newTarget == 0 { isMounted = false }
        }
        if router.isPlayerPresented != (newTarget == 1) { router.isPlayerPresented = newTarget == 1 }
    }

    /// The covers of both players make room and come back in the same step in which the flying one does the opposite.
    private func setMoving(_ isMoving: Bool) {
        self.isMoving = isMoving
        let isFlying = isMoving && !reduceMotion
        if dock.flight.isRunning != isFlying { dock.flight.isRunning = isFlying }
    }
}
