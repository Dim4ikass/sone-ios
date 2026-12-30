import Combine
import SwiftUI

/// Keep touch samples local to the transform. Updating the recognizer or looking up
/// cached artwork for every sample is particularly expensive on 120 Hz displays.
@MainActor private final class StudioShift: ObservableObject {
    @Published var x: CGFloat = 0
    let live = LiveValue()
}

private struct StudioTranslation: ViewModifier {
    @ObservedObject var shift: StudioShift
    let reduced: Bool

    func body(content: Content) -> some View {
        content.offset(x: reduced ? 0 : shift.x)
            .reports(shift.x, to: shift.live)
    }
}

/// A single adjacent item exists only while it is being revealed or settling into place.
/// The original item determines layout and hit testing throughout the handover.
struct StudioSwipe<Content: View>: View {
    private struct Pair {
        let original: Track
        let adjacent: Track
        let direction: Int
    }

    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.visualsPaused) private var paused
    @Environment(\.scenePhase) private var phase
    @State private var touch: StudioAnchor?
    @State private var landing: StudioAnchor?
    @State private var pair: Pair?
    @State private var width: CGFloat = 0
    @State private var shift = StudioShift()
    @State private var origin: CGFloat = 0
    @State private var generation = 0
    @State private var swipeCount = 0

    private let track: Track
    private let compact: Bool
    private let onHandover: ((Track) -> Void)?
    private let content: (Track) -> Content

    init(track: Track, compact: Bool = false, onHandover: ((Track) -> Void)? = nil,
         @ViewBuilder content: @escaping (Track) -> Content) {
        self.track = track
        self.compact = compact
        self.onHandover = onHandover
        self.content = content
    }

    private var pitch: CGFloat { width + 8 }
    private var active: Bool { !paused && phase == .active }

    var body: some View {
        content(pair?.original ?? track)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { value in
                if width != value { clear(); width = value }
            }
            .overlay {
                if let pair {
                    content(pair.adjacent)
                        .frame(width: width)
                        .offset(x: CGFloat(pair.direction) * pitch)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.identity)
                }
            }
            .modifier(StudioTranslation(shift: shift, reduced: reduced))
            .clipped()
            .contentShape(Rectangle())
            .gesture(DirectionalPan(
                axis: .horizontal, isExclusive: true,
                canBegin: { value, _ in
                    guard active, width > 0, value.screenStart.x > 18,
                          StudioMotion.horizontal(value.velocity),
                          track.id == audio.currentTrack?.id, track.id == audio.queue.current?.id else { return false }
                    // Capture once. A queue edit must never turn a continuing drag into a fresh gesture.
                    let anchor = StudioAnchor(audio.queue)
                    if let landing {
                        guard landing == anchor else { clear(); return false }
                        resumeDrag()
                    }
                    touch = anchor
                    return true
                },
                onChange: drag,
                onEnd: release
            ))
            .onChange(of: StudioAnchor(audio.queue)) { _, now in
                if let expected = landing ?? touch, expected != now { clear() }
            }
            .onChange(of: audio.currentTrack?.id) { _, id in
                if let expected = landing ?? touch, expected.id != id { clear() }
            }
            .onChange(of: active) { _, ready in if !ready { clear() } }
            .onChange(of: reduced) { _, _ in clear() }
            .sensoryFeedback(.impact(weight: .light), trigger: swipeCount)
            .onDisappear(perform: clear)
    }

    /// Catch a settling strip at its visible position. After a skip the adjacent
    /// item is already current, so use it as the new origin before moving again.
    private func resumeDrag() {
        generation += 1
        landing = nil
        let target = shift.x
        origin = StudioMotion.grip(live: shift.live.value, target: target, pitch: pitch)
        if target != 0, let pair {
            onHandover?(pair.adjacent)
            self.pair = Pair(original: track, adjacent: pair.original, direction: -pair.direction)
        }
        shift.x = origin
    }

    private func drag(_ value: PanValue) {
        guard let touch, !reduced else { return }
        guard touch == StudioAnchor(audio.queue), touch.id == audio.currentTrack?.id else { clear(); return }
        let offset = origin + value.translation.x
        let direction = offset < 0 ? 1 : -1
        if pair?.direction != direction {
            if let next = StudioMotion.neighbor(direction, in: audio.queue) {
                pair = Pair(original: track, adjacent: next, direction: direction)
            } else if pair != nil {
                pair = nil
            }
        }
        let next = CoverSwipe.shift(pull: offset, isOpen: pair != nil, limit: pitch)
        if shift.x != next { shift.x = next }
    }

    private func release(_ value: PanValue?) {
        guard let started = touch else { return }
        touch = nil
        guard active, started == StudioAnchor(audio.queue), started.id == audio.currentTrack?.id else {
            clear()
            return
        }
        // A mini title is often much narrower than a cover. A deliberate short drag should suffice.
        let threshold: CGFloat = compact ? min(64, max(40, width * 0.35)) : 80
        let proposed = StudioMotion.step(value, started: started, queue: audio.queue, threshold: threshold)
        let seen = pair?.direction == proposed && pair?.adjacent.id == StudioMotion.neighbor(proposed, in: audio.queue)?.id
        let step = reduced || seen ? proposed : 0
        if compact && step != 0 { swipeCount += 1 }
        if step == 1 { audio.skipForward() }
        if step == -1 { audio.skipToPrevious() }

        guard !reduced else { clear(); return }
        // The engine advances synchronously. Finish with the old pair, then show its new current item at zero offset.
        landing = StudioAnchor(audio.queue)
        let ticket = generation
        let target = -CGFloat(step) * pitch
        let movement = Motion.release(velocity: value?.velocity.x ?? 0, distance: target - shift.x, duration: 0.19)
        withAnimation(movement) { shift.x = target } completion: {
            guard generation == ticket else { return }
            if step != 0, let pair, landing == StudioAnchor(audio.queue) { onHandover?(pair.adjacent) }
            clear()
        }
    }

    private func clear() {
        guard touch != nil || landing != nil || pair != nil || shift.x != 0 || origin != 0 else { return }
        generation += 1
        touch = nil
        landing = nil
        origin = 0
        pair = nil
        if shift.x != 0 { shift.x = 0 }
    }
}
