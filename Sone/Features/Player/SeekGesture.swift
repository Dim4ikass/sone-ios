import SwiftUI

/// Readable over any artwork, placed clear of the finger and inside the horizontal edges.
struct SeekPreview: View {
    let time: TimeInterval
    let handle: SeekHandle
    let bounds: CGRect

    var body: some View {
        let target = handle.target(in: bounds)
        Text(time.playbackText)
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(Color.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.88), in: Capsule())
            .fixedSize()
            .position(x: Self.horizontal(target.midX, width: bounds.width), y: target.midY - 43)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    static func horizontal(_ x: CGFloat, width: CGFloat) -> CGFloat {
        let inset = min(52, width / 2)
        return min(width - inset, max(inset, x))
    }
}

/// Own the preview until UIKit delivers an end or cancellation. GestureState
/// can already be reset when a SwiftUI DragGesture calls onEnded.
struct SeekGesture: ViewModifier {
    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.visualsPaused) private var paused
    @Environment(\.scenePhase) private var phase
    let handle: SeekHandle
    let bounds: CGRect
    @Binding var scrub: SeekDrag?

    func body(content: Content) -> some View {
        content.contentShape(handle)
            .gesture(DirectionalPan(
                axis: handle.isCurved && handle.landscape ? .vertical : .horizontal,
                isExclusive: true,
                canBegin: { value, _ in
                    !paused && phase == .active && audio.duration > 0 &&
                        handle.accepts(value.start, in: bounds)
                },
                onChange: { value in
                    guard !paused, phase == .active else { return }
                    let anchor = StudioAnchor(audio.queue)
                    if let scrub, scrub.anchor != anchor { return }
                    let initial = scrub?.initial ?? handle
                    let shift = CGSize(width: value.translation.x, height: value.translation.y)
                    scrub = SeekDrag(initial: initial, anchor: anchor,
                                     fraction: initial.position(shift, width: bounds.width))
                },
                onEnd: { value in
                    let release = paused || phase != .active ? nil : value
                    if let time = SeekDrag.finish(&scrub, release, width: bounds.width,
                                                  duration: audio.duration, queue: audio.queue) {
                        audio.seek(to: time)
                    }
                }
            ))
            .onChange(of: phase) { _, value in if value != .active { scrub = nil } }
            .onChange(of: paused) { _, value in if value { scrub = nil } }
            .onDisappear { scrub = nil }
    }
}

struct SeekDrag: Equatable {
    let initial: SeekHandle
    let anchor: StudioAnchor
    let fraction: Double

    /// Keep ownership until release, but show the new song's actual clock immediately.
    func preview(in queue: PlaybackQueue) -> Double? {
        anchor == StudioAnchor(queue) ? fraction : nil
    }

    static func finish(_ scrub: inout SeekDrag?, _ value: PanValue?, width: CGFloat,
                       duration: Double, queue: PlaybackQueue) -> Double? {
        defer { scrub = nil }
        guard let value, let drag = scrub else { return nil }
        let shift = CGSize(width: value.translation.x, height: value.translation.y)
        return drag.time(shift, width: width, duration: duration, queue: queue)
    }

    func time(_ translation: CGSize, width: CGFloat, duration: Double, queue: PlaybackQueue) -> Double? {
        let share = initial.position(translation, width: width)
        guard share != initial.fraction else { return nil }
        return StudioMotion.seek(share, duration: duration, started: anchor, queue: queue)
    }
}

/// Keep the initial finger offset instead of jumping to the edge of the hit target.
struct SeekHandle: Shape, Equatable {
    nonisolated static let threshold: CGFloat = 4
    let fraction: Double
    let isCurved: Bool
    var landscape = false

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(target(in: rect))
        return path
    }

    nonisolated func target(in rect: CGRect) -> CGRect {
        let center = isCurved ? SilkArc(side: rect.width, landscape: landscape).point(fraction)
                              : CGPoint(x: rect.width * fraction, y: rect.height / 2)
        let size = CGFloat(44)
        return CGRect(x: rect.minX + center.x - size / 2, y: rect.minY + center.y - size / 2,
                      width: size, height: size)
    }

    nonisolated func accepts(_ point: CGPoint, in bounds: CGRect) -> Bool {
        let hit = target(in: bounds)
        return hypot(point.x - hit.midX, point.y - hit.midY) <= hit.width / 2
    }

    nonisolated func position(_ translation: CGSize, width: CGFloat) -> Double {
        guard width > 0 else { return fraction }
        if isCurved {
            guard hypot(translation.width, translation.height) >= Self.threshold else { return fraction }
            let origin = SilkArc(side: width, landscape: landscape).point(fraction)
            let point = CGPoint(x: origin.x + translation.width, y: origin.y + translation.height)
            return SilkArc(side: width, landscape: landscape).fraction(at: point)
        }
        guard abs(translation.width) >= Self.threshold, abs(translation.width) >= abs(translation.height) else { return fraction }
        return min(1, max(0, fraction + Double(translation.width / width)))
    }
}
