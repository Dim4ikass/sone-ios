import SwiftUI

/// Preview the actual neighbor under the finger. Release commits picture and metadata together.
struct InteractiveCover<Cover: View>: View {
    /// The covers as they were when the finger took them.
    private struct Strip {
        let previous: Track?
        let current: Track?
        let next: Track?
        var revealed = 0
    }

    private struct Touch {
        /// The track that played when the finger went down.
        let anchor: StudioAnchor
        /// Where the strip was at that moment, before any resistance.
        let grip: CGFloat
        /// The track has changed below the finger. The rest of this movement means nothing.
        var isVoid = false
    }

    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualsPaused) private var paused
    @Environment(\.scenePhase) private var phase

    private let side: CGFloat
    private let height: CGFloat
    private let peeks: Bool
    private let spacing: CGFloat
    private let content: (Track?) -> Cover

    @State private var strip: Strip?
    /// How far the strip has moved to the side, in points.
    @State private var shift = StudioShift()
    @State private var touch: Touch?
    @State private var landing: StudioAnchor?
    @State private var handover: TrackHandover?
    /// Makes the end of an animation that was caught or replaced stay silent.
    @State private var generation = 0
    @State private var swipes = 0

    /// - Parameters:
    ///   - side: Edge length of the cover.
    ///   - peeks: The neighbors can be seen all the time, small and pale.
    ///   - spacing: Room between two covers on their way.
    ///   - content: One cover. Built for the neighbors as well.
    init(side: CGFloat, height: CGFloat? = nil, peeks: Bool = false, spacing: CGFloat = 24, @ViewBuilder content: @escaping (Track?) -> Cover) {
        self.side = side
        self.height = height ?? side
        self.peeks = peeks
        self.spacing = spacing
        self.content = content
    }

    /// From the middle of one cover to the middle of the next one.
    private var pitch: CGFloat { max(1, peeks ? side * 0.9 : side + spacing) }

    var body: some View {
        ZStack {
            // Without peeks the neighbors exist only while they move.
            if let shown = strip ?? (peeks ? neighbors : nil) {
                if peeks || shown.revealed < 0 { neighbor(shown.previous, at: -1) }
                if peeks || shown.revealed > 0 { neighbor(shown.next, at: 1) }
            }
            placed(
                TrackTurn(track: strip?.current ?? audio.currentTrack, handover: handover, style: .page, content: content),
                at: 0
            )
        }
        .frame(width: side, height: height)
        .contentShape(Rectangle())
        .gesture(DirectionalPan(
            axis: .horizontal,
            isExclusive: true,
            canBegin: { value, _ in
                !paused && phase == .active && audio.currentTrack != nil &&
                    audio.currentTrack?.id == audio.queue.current?.id && StudioMotion.horizontal(value.velocity)
            },
            onChange: drag,
            onEnd: release
        ))
        .playbackFeedback(trigger: swipes)
        .onChange(of: pitch) { _, _ in invalidate() }
        .onChange(of: audio.currentTrack?.id) { _, id in
            if let expected = landing ?? touch?.anchor, expected.id != id { invalidate() }
        }
        .onChange(of: StudioAnchor(audio.queue)) { _, now in
            if let expected = landing ?? touch?.anchor, expected != now { invalidate() }
        }
        .onChange(of: paused || phase != .active) { _, stopped in if stopped { invalidate() } }
        .onChange(of: reduceMotion) { _, _ in invalidate() }
        .onDisappear(perform: letGo)
        .modifier(CoverAdjustment())
        .modifier(OpenArtwork())
    }

    // MARK: - Covers

    /// What a swipe would lead to right now. The same places as behind the buttons, so shuffle and repeat count.
    private var neighbors: Strip {
        let queue = audio.queue
        return Strip(
            previous: audio.canSkipToPrevious ? StudioMotion.neighbor(-1, in: queue) : nil,
            current: audio.currentTrack,
            next: StudioMotion.neighbor(1, in: queue)
        )
    }

    @ViewBuilder
    private func neighbor(_ track: Track?, at slot: CGFloat) -> some View {
        if let track {
            placed(content(track), at: slot)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .transition(.identity)
        }
    }

    /// - Parameter slot: -1 for the previous cover, 0 for the current one, 1 for the next one.
    private func placed<Page: View>(_ page: Page, at slot: CGFloat) -> some View {
        page
            .frame(width: side, height: height)
            .modifier(CoverPlacement(shift: shift, pitch: pitch, slot: slot, peeks: peeks))
    }

    // MARK: - Finger

    private func drag(_ value: PanValue) {
        if touch == nil { grab() }
        guard let touch, !touch.isVoid, let strip else { return }
        let pull = touch.grip + value.translation.x
        let direction = pull < 0 ? 1 : -1
        if strip.revealed != direction { self.strip?.revealed = direction }
        let isOpen = (pull < 0 ? strip.next : strip.previous) != nil
        let next = !isOpen && spacing == 0 ? 0 : CoverSwipe.shift(pull: pull, isOpen: isOpen, limit: pitch)
        if shift.x != next { shift.x = next }
    }

    /// Takes the covers where they are, also in the middle of an animation.
    private func grab() {
        generation += 1
        landing = nil
        let target = shift.x
        let start = reduceMotion ? 0 : StudioMotion.grip(live: shift.live.value, target: target, pitch: pitch)
        var grip = start
        if !reduceMotion {
            let now = neighbors
            strip = now
            shift.x = start
            if target == 0 && (start < 0 ? now.next : now.previous) == nil { grip = start / CoverSwipe.resistance }
        } else {
            // "Reduce motion" may have been switched on while covers were still on their way.
            strip = nil
            shift.x = 0
        }
        touch = Touch(anchor: StudioAnchor(audio.queue), grip: grip)
    }

    /// - Parameter value: Nil when the system took the finger away.
    private func release(_ value: PanValue?) {
        guard let touch else { return }
        self.touch = nil
        guard !touch.isVoid else { return }
        let velocity = value?.velocity.x ?? 0
        let step = value.map {
            CoverSwipe.step(pull: touch.grip + $0.translation.x, velocity: velocity, side: side)
        } ?? 0
        let now = neighbors
        let wanted = step > 0 ? now.next : now.previous
        let seen = step > 0 ? strip?.next : strip?.previous
        // Shuffle, repeat or the queue may have changed while the finger was down. Never open an unseen song.
        guard step != 0, strip == nil || strip?.revealed == step, touch.anchor == StudioAnchor(audio.queue),
              touch.anchor.id == audio.currentTrack?.id,
              let wanted, strip == nil || seen?.id == wanted.id else {
            if strip != nil { settle(to: 0, velocity: velocity) }
            return
        }
        swipes += 1
        handover = TrackHandover(number: (handover?.number ?? 0) + 1, track: wanted)
        if step > 0 { audio.skipForward() } else { audio.skipToPrevious() }
        guard !reduceMotion, strip != nil, audio.currentTrack?.id == wanted.id else { letGo(); return }
        settle(to: -CGFloat(step) * pitch, velocity: velocity)
    }

    // MARK: - Rest

    /// The view goes away, maybe without an end of the gesture or of the animation. Nothing of it may stay for the
    /// next finger.
    private func letGo() {
        generation += 1
        touch = nil
        land()
    }

    private func settle(to target: CGFloat, velocity: CGFloat) {
        generation += 1
        let current = generation
        landing = StudioAnchor(audio.queue)
        let movement = Motion.release(velocity: velocity, distance: target - shift.x, duration: 0.21)
        withAnimation(movement, completionCriteria: .removed) {
            shift.x = target
        } completion: {
            if generation == current { land() }
        }
    }

    private func land() {
        landing = nil
        strip = nil
        shift.x = 0
        shift.live.value = 0
    }

    private func invalidate() {
        generation += 1
        touch?.isVoid = true
        land()
    }
}

struct CoverAdjustment: ViewModifier {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @State private var skips = 0

    func body(content: Content) -> some View {
        content.accessibilityElement(children: .ignore)
            .accessibilityLabel(localization[.swipeArtCover])
            .accessibilityValue(audio.currentTrack.map { localization.title(of: $0) } ?? "")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment where audio.canSkipForward: audio.skipForward()
                case .decrement where audio.canSkipToPrevious: audio.skipToPrevious()
                default: return
                }
                skips += 1
            }
            .playbackFeedback(trigger: skips)
    }
}

/// Keep drag updates local to placement, without rebuilding the artwork or its gesture recognizer.
private struct CoverPlacement: ViewModifier {
    @ObservedObject var shift: StudioShift
    let pitch: CGFloat
    let slot: CGFloat
    let peeks: Bool

    func body(content: Content) -> some View {
        let place = slot + shift.x / pitch
        let away = min(1, abs(place))
        content
            .scaleEffect(peeks ? 1 - 0.3 * away : 1)
            .opacity(peeks ? 1 - 0.45 * Double(away) : 1)
            .offset(x: place * pitch)
            .zIndex(Double(1 - away))
            .reports(shift.x, to: slot == 0 ? shift.live : nil)
    }
}

/// What a sideways movement on the cover means.
enum CoverSwipe {
    /// Share of the movement that is left where the queue has no further track.
    static let resistance: CGFloat = 0.15

    static func shift(pull: CGFloat, isOpen: Bool, limit: CGFloat) -> CGFloat {
        max(-limit, min(limit, pull * (isOpen ? 1 : resistance)))
    }

    /// 1 for the next track, -1 for the previous one, 0 to stay. A short flick counts as much as a long pull.
    static func step(pull: CGFloat, velocity: CGFloat, side: CGFloat) -> Int {
        let projected = pull + velocity * 0.12
        // A flick back against the pull takes the change back.
        guard abs(projected) > side * 0.3, projected * pull > 0 else { return 0 }
        return projected < 0 ? 1 : -1
    }
}
