import SwiftUI

/// A local clock only for visible progress. Audio state and queue changes still arrive while paused.
struct StudioProgress: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var scrub: SeekDrag?
    let compact: Bool

    init(compact: Bool) { self.compact = compact }

    var body: some View {
        PlaybackClock(compact: compact, scrub: scrub) { sample in
            let duration = sample.duration
            let time = sample.time
            let share = sample.fraction
            if compact {
                rail(share, height: 2)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            } else {
                VStack(spacing: -13) {
                    seekBar(share, time: time)
                    HStack {
                        Text(time.playbackText)
                        Spacer(minLength: 0)
                        Text(duration > 0 ? "−" + (duration - time).playbackText : "–:––")
                    }
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(Color.white.opacity(0.92))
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
    }

    private func rail(_ share: Double, height: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color.white.opacity(0.25))
            Capsule().fill(Color.white).scaleEffect(x: share, anchor: .leading)
        }
        .frame(height: height)
    }

    private func seekBar(_ share: Double, time: TimeInterval) -> some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let handle = SeekHandle(fraction: share, isCurved: false)
            let held = scrub?.preview(in: audio.queue) != nil
            let bounds = CGRect(origin: .zero, size: proxy.size)
            ZStack(alignment: .leading) {
                rail(share, height: 4)
                Circle().fill(Color.white)
                    .frame(width: 16, height: 16)
                    .scaleEffect(held ? 1.45 : 1)
                    .animation(reduced ? nil : Motion.snappy, value: held)
                    .offset(x: share * width - 8)
            }
            .frame(height: 44)
            .overlay {
                if held { SeekPreview(time: time, handle: handle, bounds: bounds) }
            }
            .modifier(SeekGesture(handle: handle, bounds: bounds, scrub: $scrub))
        }
        .frame(height: 44)
    }
}
