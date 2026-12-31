import SwiftUI

/// A repeated track ID still identifies different positions in the queue.
struct StudioAnchor: Equatable {
    let id: String?
    let index: Int
    let occurrence: Int?
    let revision: Int
    let repeatMode: RepeatMode
    let shuffle: ShuffleMode
    let previous: Int?
    let next: Int?

    init(_ queue: PlaybackQueue) {
        id = queue.current?.id
        index = queue.index
        occurrence = queue.currentPosition
        revision = queue.revision
        repeatMode = queue.repeatMode
        shuffle = queue.shuffle
        previous = queue.index > 0 ? queue.positions[queue.index - 1] : nil
        next = queue.skipTarget.map { queue.positions[$0] }
    }
}

enum StudioMotion {
    static func horizontal(_ velocity: CGPoint) -> Bool { abs(velocity.x) > abs(velocity.y) * 1.2 }
    static func vertical(_ velocity: CGPoint) -> Bool { abs(velocity.y) > abs(velocity.x) * 1.2 }

    static func closes(_ offset: CGFloat, height: CGFloat, velocity: CGFloat) -> Bool {
        height > 0 && Motion.projected(offset, velocity: velocity) >= height * 0.25
    }

    /// Convert a settling strip to the current track's coordinates without carrying overshoot.
    static func grip(live: CGFloat, target: CGFloat, pitch: CGFloat) -> CGFloat {
        guard pitch > 0 else { return 0 }
        let offset = min(pitch, max(-pitch, live - target))
        return target < 0 ? max(0, offset) : target > 0 ? min(0, offset) : offset
    }

    /// Follow the transport buttons' order, including smart shuffle and wrapping at the end.
    static func neighbor(_ step: Int, in queue: PlaybackQueue) -> Track? {
        guard queue.current != nil else { return nil }
        if step == 1, let next = queue.skipTarget, next != queue.index { return queue[next] }
        if step == -1, queue.index > 0 { return queue[queue.index - 1] }
        return nil
    }

    static func step(_ value: PanValue?, started: StudioAnchor?, queue: PlaybackQueue,
                     threshold: CGFloat = 80, origin: CGFloat = 0) -> Int {
        guard let value, started == StudioAnchor(queue), queue.current != nil else { return 0 }
        // A caught spring starts at the same offset for drawing and for the release decision.
        let pull = origin + value.translation.x
        let distance = Motion.projected(pull, velocity: value.velocity.x)
        guard distance * pull > 0 else { return 0 }
        if distance < -threshold && neighbor(1, in: queue) != nil { return 1 }
        if distance > threshold && neighbor(-1, in: queue) != nil { return -1 }
        return 0
    }

    static func seek(_ fraction: Double, duration: Double, started: StudioAnchor?, queue: PlaybackQueue) -> Double? {
        guard started == StudioAnchor(queue), queue.current != nil, duration > 0, duration.isFinite,
              fraction.isFinite else { return nil }
        return min(1, max(0, fraction)) * duration
    }
}

struct StudioPlayerLayer: View {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var lift: PlayerLift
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
            .modifier(MovingPlayer(sheet: lift.sheet, slots: lift.slots, height: travel, fades: reduced, docked: true))
            .ignoresSafeArea()
            .onChange(of: travel, initial: true) { _, value in lift.travel = value }
            .gesture(DirectionalPan(
                axis: .vertical, isExclusive: true,
                canBegin: { value, view in
                    lift.mounted && StudioMotion.vertical(value.velocity)
                        && (!lift.settled || (value.velocity.y > 0 && view?.isScrolledToTop != false))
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
