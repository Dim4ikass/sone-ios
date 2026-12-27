import SwiftUI

/// The large cover of the player. A swipe to the side pulls the real cover of the neighbor in the queue along with the
/// finger. Changes that do not come from the finger turn the page as before, see `TrackTurn`.
///
/// With "reduce motion" nothing follows the finger. The swipe still works and both covers fade into each other.
struct InteractiveCover<Cover: View>: View {
    /// The covers as they were when the finger took them.
    private struct Strip {
        let previous: Track?
        let current: Track?
        let next: Track?
        /// 1 for the next track and -1 for the previous one, once the finger has let go to change it.
        var step = 0

        var incoming: Track? { step > 0 ? next : previous }
    }

    private struct Touch {
        /// The track that played when the finger went down.
        let track: Track.ID?
        /// Where the strip was at that moment, before any resistance.
        let grip: CGFloat
        /// The track has changed below the finger. The rest of this movement means nothing.
        var isVoid = false
    }

    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let side: CGFloat
    private let peeks: Bool
    private let spacing: CGFloat
    private let content: (Track?) -> Cover

    @State private var strip: Strip?
    /// How far the strip has moved to the side, in points.
    @State private var shift: CGFloat = 0
    @State private var touch: Touch?
    @State private var handover: TrackHandover?
    /// Makes the end of an animation that was caught or replaced stay silent.
    @State private var generation = 0
    @State private var swipes = 0
    @State private var live = LiveValue()

    /// - Parameters:
    ///   - side: Edge length of the cover.
    ///   - peeks: The neighbors can be seen all the time, small and pale.
    ///   - spacing: Room between two covers on their way.
    ///   - content: One cover. Built for the neighbors as well.
    init(side: CGFloat, peeks: Bool = false, spacing: CGFloat = 24, @ViewBuilder content: @escaping (Track?) -> Cover) {
        self.side = side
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
                neighbor(shown.previous, at: -1)
                neighbor(shown.next, at: 1)
            }
            placed(
                TrackTurn(track: strip?.current ?? audio.currentTrack, handover: handover, style: .page, content: content),
                at: 0
            )
        }
        .frame(width: side, height: side)
        .reports(shift, to: live)
        .contentShape(Rectangle())
        .gesture(DirectionalPan(
            axis: .horizontal,
            isExclusive: true,
            canBegin: { _, _ in audio.currentTrack != nil },
            onChange: drag,
            onEnd: release
        ))
        .sensoryFeedback(.impact(weight: .light), trigger: swipes)
        .onChange(of: audio.currentTrack?.id) { _, _ in trackChanged() }
        .onDisappear(perform: letGo)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(localization[.swipeArtCover])
        .accessibilityValue(audio.currentTrack.map { localization.title(of: $0) } ?? "")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: audio.skipForward()
            case .decrement: audio.skipToPrevious()
            @unknown default: break
            }
        }
    }

    // MARK: - Covers

    /// What a swipe would lead to right now. The same places as behind the buttons, so shuffle and repeat count.
    private var neighbors: Strip {
        let queue = audio.queue
        return Strip(
            previous: audio.canSkipToPrevious ? queue[queue.index - 1] : nil,
            current: audio.currentTrack,
            next: queue.skipTarget.map { queue[$0] }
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
        let place = slot + shift / pitch
        let away = min(1, abs(place))
        return page
            .frame(width: side, height: side)
            .scaleEffect(peeks ? 1 - 0.3 * away : 1)
            .opacity(peeks ? 1 - 0.45 * Double(away) : 1)
            .offset(x: place * pitch)
            .zIndex(Double(1 - away))
    }

    // MARK: - Finger

    private func drag(_ value: PanValue) {
        if touch == nil { grab() }
        guard let touch, !touch.isVoid, let strip else { return }
        let pull = touch.grip + value.translation.x
        let isOpen = (pull < 0 ? strip.next : strip.previous) != nil
        shift = CoverSwipe.shift(pull: pull, isOpen: isOpen, limit: pitch)
    }

    /// Takes the covers where they are, also in the middle of an animation.
    private func grab() {
        generation += 1
        var start = reduceMotion ? 0 : live.value
        if let strip, strip.step != 0 {
            // Seen from the cover that is on its way in.
            start += CGFloat(strip.step) * pitch
            land()
        }
        var grip = start
        if !reduceMotion {
            let now = neighbors
            strip = now
            shift = start
            if (start < 0 ? now.next : now.previous) == nil { grip = start / CoverSwipe.resistance }
        } else {
            // "Reduce motion" may have been switched on while covers were still on their way.
            strip = nil
            shift = 0
        }
        touch = Touch(track: audio.currentTrack?.id, grip: grip)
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
        guard step != 0, touch.track == audio.currentTrack?.id, let wanted, strip == nil || seen?.id == wanted.id else {
            if strip != nil { settle(to: 0, velocity: velocity) }
            return
        }
        swipes += 1
        strip?.step = step
        if step > 0 { audio.skipForward() } else { audio.skipToPrevious() }
        // With "reduce motion" there is no strip, and `TrackTurn` fades to the new cover by itself.
        if strip != nil { settle(to: -CGFloat(step) * pitch, velocity: velocity) }
    }

    // MARK: - Rest

    /// The view goes away, maybe without an end of the gesture or of the animation. Nothing of it may stay for the
    /// next finger.
    private func letGo() {
        generation += 1
        touch = nil
        land()
        live.value = 0
    }

    private func settle(to target: CGFloat, velocity: CGFloat) {
        generation += 1
        let current = generation
        withAnimation(reduceMotion ? nil : Motion.release(velocity: velocity, distance: target - shift)) {
            shift = target
        } completion: {
            if generation == current { land() }
        }
    }

    /// The covers have come to rest. `TrackTurn` takes the new one over without turning the page a second time.
    private func land() {
        if let strip, strip.step != 0 {
            handover = TrackHandover(number: (handover?.number ?? 0) + 1, track: strip.incoming)
        }
        strip = nil
        shift = 0
    }

    /// The end of a song, a button or a remote control.
    private func trackChanged() {
        let id = audio.currentTrack?.id
        if let strip, strip.step != 0 {
            // The swipe itself, or something that overtook it: then show its result first and turn on from there.
            guard id != strip.incoming?.id else { return }
            generation += 1
            land()
            return
        }
        if let touch, touch.track != id { self.touch?.isVoid = true }
        if strip != nil {
            generation += 1
            withAnimation(reduceMotion ? nil : Motion.smooth) {
                strip = nil
                shift = 0
            }
        }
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
