import SwiftUI

/// A local clock only for visible progress. Audio state and queue changes still arrive while paused.
struct StudioProgress: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.visualsPaused) private var paused
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var scrub: SeekDrag?
    let compact: Bool

    init(compact: Bool) { self.compact = compact }

    var body: some View {
        let stopped = paused || !audio.isPlaying || phase != .active || scrub != nil
        TimelineView(.animation(minimumInterval: compact ? 0.25 : 0.1, paused: stopped)) { _ in
            let duration = audio.duration
            let fraction = scrub?.anchor == StudioAnchor(audio.queue) ? scrub?.fraction : nil
            let time = fraction.map { $0 * duration } ?? audio.currentTime
            let share = duration > 0 ? min(1, max(0, time / duration)) : 0
            if compact {
                rail(share, height: 2)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            } else {
                VStack(spacing: -13) {
                    seekBar(share)
                    HStack {
                        Text(time.playbackText)
                        Spacer(minLength: 0)
                        Text("−" + max(0, duration - time).playbackText)
                    }
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(Studio.secondary)
                    .allowsHitTesting(false)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(localization[.playbackPosition])
                .accessibilityValue(time.playbackText)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: audio.seek(to: min(duration, time + 10))
                    case .decrement: audio.seek(to: max(0, time - 10))
                    @unknown default: break
                    }
                }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: scrub != nil) { _, grabbed in grabbed }
        .onChange(of: phase) { _, value in if value != .active { scrub = nil } }
        .onChange(of: paused) { _, value in if value { scrub = nil } }
        .onDisappear { scrub = nil }
    }

    private func rail(_ share: Double, height: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color.white.opacity(0.25))
            Capsule().fill(Color.white).scaleEffect(x: share, anchor: .leading)
        }
        .frame(height: height)
    }

    private func seekBar(_ share: Double) -> some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let handle = SeekHandle(fraction: share, isCurved: false)
            let bounds = CGRect(origin: .zero, size: proxy.size)
            ZStack(alignment: .leading) {
                rail(share, height: 4)
                Circle().fill(Color.white)
                    .frame(width: 12, height: 12)
                    .scaleEffect(scrub == nil ? 1 : 1.4)
                    .animation(reduced ? nil : Motion.snappy, value: scrub != nil)
                    .offset(x: share * width - 6)
            }
            .frame(height: 44)
            .contentShape(handle)
            .gesture(DirectionalPan(
                axis: .horizontal, isExclusive: true,
                canBegin: { value, _ in
                    !paused && phase == .active && audio.duration > 0 &&
                    handle.accepts(value.start, in: bounds) && StudioMotion.horizontal(value.velocity)
                },
                onChange: { value in
                    guard !paused && phase == .active else { return }
                    let initial = scrub?.initial ?? handle
                    let anchor = scrub?.anchor ?? StudioAnchor(audio.queue)
                    guard anchor == StudioAnchor(audio.queue) else { return }
                    let shift = CGSize(width: value.translation.x, height: value.translation.y)
                    scrub = SeekDrag(initial: initial, anchor: anchor, fraction: initial.position(shift, width: width))
                },
                onEnd: { value in
                    let drag = scrub
                    scrub = nil
                    guard !paused, phase == .active, let value, let drag else { return }
                    let shift = CGSize(width: value.translation.x, height: value.translation.y)
                    guard let time = drag.time(shift, width: width, duration: audio.duration, queue: audio.queue)
                    else { return }
                    audio.seek(to: time)
                }
            ))
        }
        .frame(height: 44)
    }
}
