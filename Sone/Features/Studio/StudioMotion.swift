import SwiftUI

/// A repeated track ID still identifies different positions in the queue.
struct StudioAnchor: Equatable {
    let id: String?
    let index: Int
    let occurrence: Int?
    let revision: Int
    let repeatMode: RepeatMode

    init(_ queue: PlaybackQueue) {
        id = queue.current?.id
        index = queue.index
        occurrence = queue.currentPosition
        revision = queue.revision
        repeatMode = queue.repeatMode
    }
}

enum StudioMotion {
    static func horizontal(_ velocity: CGPoint) -> Bool { abs(velocity.x) > abs(velocity.y) * 1.2 }
    static func vertical(_ velocity: CGPoint) -> Bool { abs(velocity.y) > abs(velocity.x) * 1.2 }

    static func opens(_ value: PanValue?) -> Bool {
        guard let value else { return false }
        return Motion.projected(value.translation.y, velocity: value.velocity.y) <= -40
    }

    static func closes(_ offset: CGFloat, height: CGFloat, velocity: CGFloat) -> Bool {
        height > 0 && Motion.projected(offset, velocity: velocity) >= height * 0.25
    }

    /// Follow the transport buttons' order, including smart shuffle and wrapping at the end.
    static func neighbor(_ step: Int, in queue: PlaybackQueue) -> Track? {
        guard queue.current != nil else { return nil }
        if step == 1, let next = queue.skipTarget, next != queue.index { return queue[next] }
        if step == -1, queue.index > 0 { return queue[queue.index - 1] }
        return nil
    }

    static func step(_ value: PanValue?, started: StudioAnchor?, queue: PlaybackQueue) -> Int {
        guard let value, started == StudioAnchor(queue), queue.current != nil else { return 0 }
        let distance = Motion.projected(value.translation.x, velocity: value.velocity.x)
        if distance < -80 && neighbor(1, in: queue) != nil { return 1 }
        if distance > 80 && neighbor(-1, in: queue) != nil { return -1 }
        return 0
    }

    static func seek(_ fraction: Double, duration: Double, started: StudioAnchor?, queue: PlaybackQueue) -> Double? {
        guard started == StudioAnchor(queue), queue.current != nil, duration > 0, duration.isFinite,
              fraction.isFinite else { return nil }
        return min(1, max(0, fraction)) * duration
    }
}

/// Only the sheet transform observes individual drag samples.
@MainActor
final class StudioLift: ObservableObject {
    let sheet = PlayerSheet()
    @Published private(set) var mounted = false
    @Published private(set) var settled = false
    // Keep details and the system route picker alive during a cancelled dismissal.
    // First insertion happens only at the end of the opening animation.
    private(set) var entered = false
    private(set) var opening = false
    private var start: CGFloat?
    private var generation = 0
    var travel: CGFloat = 1

    /// A vanished source cancels any in-flight movement, including a late release from the mini.
    func dismissIfEmpty(track: Track?, live: Bool, router: AppRouter) {
        guard track == nil, !live else { return }
        generation += 1
        start = nil
        opening = false
        entered = false
        if mounted { mounted = false }
        if settled { settled = false }
        sheet.closure = 1
        if router.playerHasEntered { router.playerHasEntered = false }
        if router.isPlayerPresented { router.isPlayerPresented = false }
    }

    func pull(_ value: PanValue, fromMini: Bool) {
        if start == nil {
            generation += 1
            if settled { settled = false }
            start = fromMini ? 1 : sheet.live.value
            if !mounted { mounted = true }
        }
        let next = min(1, max(0, (start ?? 0) + value.translation.y / travel))
        if sheet.closure != next { sheet.closure = next }
    }

    func release(_ value: PanValue?, fromMini: Bool, router: AppRouter, reduced: Bool) {
        guard start != nil else { return }
        let speed = value?.velocity.y ?? 0
        let close = value != nil && StudioMotion.closes(sheet.closure * travel, height: travel, velocity: speed)
        move(open: fromMini ? StudioMotion.opens(value) : !close, router: router, reduced: reduced, speed: speed)
    }

    func move(open: Bool, router: AppRouter, reduced: Bool, speed: CGFloat = 0) {
        generation += 1
        let ticket = generation
        start = nil
        opening = open
        if !mounted { mounted = true }
        if settled { settled = false }
        if open {
            UIApplication.shared.endEditing()
            if !router.isPlayerPresented { router.isPlayerPresented = true }
        }
        let target: CGFloat = open ? 0 : 1
        let movement = Motion.release(velocity: speed, distance: (target - sheet.closure) * travel,
                                      duration: open ? 0.285 : 0.31)
        withAnimation(reduced ? .easeOut(duration: 0.12) : movement, completionCriteria: .removed) {
            sheet.closure = target
        } completion: {
            guard self.generation == ticket else { return }
            self.entered = open
            if router.playerHasEntered != open { router.playerHasEntered = open }
            if self.mounted != open { self.mounted = open }
            if self.settled != open { self.settled = open }
            if !open, router.isPlayerPresented { router.isPlayerPresented = false }
        }
    }
}

struct StudioPlayerLayer: View {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var lift: StudioLift
    @Environment(\.visualsPaused) private var paused
    @Environment(\.accessibilityReduceMotion) private var reduced
    let barHeight: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let height = proxy.size.height + insets.top + insets.bottom
            let travel = max(1, height - insets.bottom - barHeight)
            ZStack {
                if lift.mounted {
                    StudioPlayer(insets: insets)
                        .environment(\.visualsPaused, paused || !lift.settled)
                        .transition(.identity)
                }
            }
            .frame(width: proxy.size.width + insets.leading + insets.trailing, height: height)
            .modifier(MovingPlayer(sheet: lift.sheet, height: travel, fades: reduced))
            .ignoresSafeArea()
            .onChange(of: travel, initial: true) { _, value in lift.travel = value }
            .gesture(DirectionalPan(
                axis: .vertical, isExclusive: true,
                canBegin: { value, view in
                    lift.mounted && StudioMotion.vertical(value.velocity) && view?.isScrolledToTop != false
                        && (value.velocity.y > 0 || !lift.settled)
                },
                onChange: { lift.pull($0, fromMini: false) },
                onEnd: { lift.release($0, fromMini: false, router: router, reduced: reduced) }
            ))
        }
        .allowsHitTesting(lift.mounted)
        .accessibilityHidden(!router.isPlayerPresented)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { lift.move(open: false, router: router, reduced: reduced) }
        .onChange(of: router.isPlayerPresented, initial: true) { _, open in
            if open != lift.opening { lift.move(open: open, router: router, reduced: reduced) }
        }
    }
}
