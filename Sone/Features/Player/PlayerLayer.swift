import SwiftUI

/// Only the sheet transform observes individual drag samples.
@MainActor
final class PlayerLift: ObservableObject {
    private let studio: Bool
    init(studio: Bool = false) { self.studio = studio }

    let sheet = PlayerSheet()
    let slots = ArtworkSlots()
    @Published private(set) var mounted = false
    @Published private(set) var settled = false
    // Keep the system route picker alive during a cancelled dismissal.
    private(set) var entered = false
    private(set) var opening = false
    private var gesture: (fromMini: Bool, start: CGFloat?)?
    private var generation = 0
    var travel: CGFloat = 1

    /// A vanished source cancels any in-flight movement, including a late release from the mini.
    func dismissIfEmpty(track: Track?, live: Bool, router: AppRouter) {
        guard track == nil, !live else { return }
        generation += 1
        gesture = nil
        opening = false
        entered = false
        if mounted { mounted = false }
        if settled { settled = false }
        sheet.closure = 1
        slots.reset()
        if router.playerHasEntered { router.playerHasEntered = false }
        if router.isPlayerPresented { router.isPlayerPresented = false }
    }

    /// Only a new recognizer may take hold. A late movement after dismissal has no owner.
    func beginPull(fromMini: Bool) -> Bool {
        guard gesture?.start == nil, fromMini || mounted else { return false }
        gesture = (fromMini, nil)
        return true
    }

    func pull(_ value: PanValue, fromMini: Bool) {
        guard gesture?.fromMini == fromMini else { return }
        if gesture?.start == nil {
            generation += 1
            if settled { settled = false }
            gesture?.start = fromMini && !mounted ? 1 : sheet.live.value
            if !mounted { mounted = true }
        }
        let next = min(1, max(0, (gesture?.start ?? 0) + value.translation.y / travel))
        if sheet.closure != next { sheet.closure = next }
    }

    func release(_ value: PanValue?, fromMini: Bool, router: AppRouter, reduced: Bool) {
        guard gesture?.fromMini == fromMini, let start = gesture?.start else { return }
        let speed = value?.velocity.y ?? 0
        let offset = max(0, start * travel + (value?.translation.y ?? 0))
        let close = studio ? StudioMotion.closes(offset, height: travel, velocity: speed)
                           : SheetMotion.closes(offset: offset, velocity: speed)
        let open: Bool
        if let value, start > 0, start < 1 {
            open = SheetMotion.resumesOpen(start: start, translation: value.translation.y, velocity: speed)
        } else {
            open = value == nil ? opening : (fromMini ? SheetMotion.opens(value) : !close)
        }
        move(open: open, router: router, reduced: reduced, speed: speed)
    }

    func move(open: Bool, router: AppRouter, reduced: Bool, speed: CGFloat = 0) {
        generation += 1
        let ticket = generation
        gesture = nil
        opening = open
        if !open && router.playerHasEntered { router.playerHasEntered = false }
        if !mounted { mounted = true }
        if settled { settled = false }
        if open {
            if !entered { UIApplication.shared.endEditing() }
            if !router.isPlayerPresented { router.isPlayerPresented = true }
        }
        let target: CGFloat = open ? 0 : 1
        let distance = (target - sheet.live.value) * travel
        let movement = speed == 0 ? Motion.sheet : Motion.sheetRelease(velocity: speed, distance: distance)
        withAnimation(reduced ? .easeOut(duration: 0.12) : movement, completionCriteria: .removed) {
            sheet.closure = target
        } completion: {
            guard self.generation == ticket else { return }
            self.entered = open
            if router.playerHasEntered != open { router.playerHasEntered = open }
            if self.mounted != open { self.mounted = open }
            if self.settled != open { self.settled = open }
            if !open { self.slots.reset() }
            if !open, router.isPlayerPresented { router.isPlayerPresented = false }
        }
    }
}

/// The full-screen player above everything else. It is one sheet that moves with the finger and can be caught at any
/// moment. Nothing in it is measured or laid out again on the way.
struct PlayerLayer: View {
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualsPaused) private var covered
    @EnvironmentObject private var lift: PlayerLift

    var body: some View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            let height = max(1, geometry.size.height + insets.top + insets.bottom)
            ZStack {
                // It moves by itself, which would cost power behind a closed player.
                if lift.mounted {
                    PlayerSurface(station: radio.station, insets: insets, pauseControls: covered || !lift.settled)
                        .environment(\.closePlayer, close)
                        .transition(.identity)
                }
            }
            .frame(width: geometry.size.width + insets.leading + insets.trailing, height: height)
            .modifier(MovingPlayer(sheet: lift.sheet, slots: lift.slots, height: height, fades: reduceMotion))
            .ignoresSafeArea()
            .onChange(of: height, initial: true) { _, value in lift.travel = value }
            .modifier(PlayerPull(studio: false))
        }
        .allowsHitTesting(lift.mounted)
        .accessibilityHidden(!router.isPlayerPresented)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close() }
        .onChange(of: router.isPlayerPresented, initial: true) { _, open in
            if open != lift.opening { lift.move(open: open, router: router, reduced: reduceMotion) }
        }
    }

    private func close() {
        guard lift.opening else { return }
        lift.move(open: false, router: router, reduced: reduceMotion)
    }
}

struct PlayerPull: ViewModifier {
    @EnvironmentObject private var lift: PlayerLift
    @EnvironmentObject private var router: AppRouter
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    let studio: Bool

    func body(content: Content) -> some View {
        content.gesture(DirectionalPan(
            axis: .vertical, isExclusive: true,
            canBegin: { value, view in
                phase == .active && (!studio || StudioMotion.vertical(value.velocity)) &&
                    (!lift.settled || (value.velocity.y > 0 && view?.isScrolledToTop != false)) &&
                    lift.beginPull(fromMini: false)
            },
            onChange: { value in
                lift.pull(value, fromMini: false)
                // Revoke rotation on the first actual drag. Keep loaded details through a reversal.
                if !lift.settled && router.playerHasEntered { router.playerHasEntered = false }
            },
            onEnd: { lift.release($0, fromMini: false, router: router, reduced: reduced) }
        ))
        .onChange(of: phase) { _, state in
            if state != .active { lift.release(nil, fromMini: false, router: router, reduced: reduced) }
        }
    }
}

/// Only playback clocks and the sheet transform tick during a lift.
private struct PlayerSurface: View {
    @Environment(\.appDesign) private var design
    let station: RadioStation?
    let insets: EdgeInsets
    let pauseControls: Bool

    var body: some View {
        ZStack {
            if design == .scrapbook && station == nil {
                WallpaperView(showsMotion: false)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            } else {
                PlayerBackdrop().environment(\.visualsPaused, pauseControls)
            }
            Group {
                if let station {
                    RadioPlayerScreen(station: station, insets: insets)
                } else {
                    PlayerScreen(insets: insets)
                }
            }
            .environment(\.visualsPaused, pauseControls)
        }
    }
}
