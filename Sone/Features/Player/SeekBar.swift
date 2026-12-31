import SwiftUI

/// Progress bar that follows the finger. The engine seeks once, when the finger lifts.
struct SeekBar: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var scrub: SeekDrag?

    private var isScrubbing: Bool { scrub?.preview(in: audio.queue) != nil }
    /// Edge of the cover slot for the curved rail of Silk portrait, which lies over the whole slot. Nil for a
    /// straight bar.
    let diameter: CGFloat?

    let landscape: Bool

    init(diameter: CGFloat? = nil, landscape: Bool = false) {
        self.landscape = landscape
        self.diameter = diameter
    }

    var body: some View {
        PlaybackClock(scrub: scrub) { sample in
            let duration = sample.duration
            let time = sample.time
            let spoken = SeekAccessibility(label: localization[.playbackPosition],
                                           value: "\(time.playbackText) / \(duration.playbackText)",
                                           step: { audio.seek(to: audio.currentTime + $0) })
            let fraction = sample.fraction
            let remaining = duration > 0 ? "-" + (duration - time).playbackText : "--:--"
            Group {
                if let side = diameter {
                    let arc = SilkArc(side: side, landscape: landscape)
                    bar(fraction: fraction, time: time)
                        .overlay {
                            ZStack {
                                stamp(time.playbackText, arc: arc, at: 0)
                                stamp(remaining, arc: arc, at: 1)
                            }
                            .allowsHitTesting(false)
                        }
                } else {
                    VStack(spacing: 2) {
                        bar(fraction: fraction, time: time)
                        HStack {
                            clock(time.playbackText)
                            Spacer()
                            LiveEnvelope()
                            Spacer()
                            clock(remaining)
                        }
                        .font(ActiveDesign.tokens.clockFont)
                        .monospacedDigit()
                        .foregroundStyle(isScrubbing ? .primary : .secondary)
                    }
                }
            }
            .modifier(spoken)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: isScrubbing) { _, active in active }
    }

    private func stamp(_ value: String, arc: SilkArc, at fraction: Double) -> some View {
        let pt = arc.point(fraction, offset: 15)
        return Text(value).font(.caption2).monospacedDigit().foregroundStyle(.secondary)
            .rotationEffect(.degrees(arc.angle(fraction) * 180 / .pi - 90))
            .position(x: pt.x, y: pt.y)
    }

    @ViewBuilder
    private func clock(_ text: String) -> some View {
        if design == .neon {
            LEDClock(text: text)
        } else {
            Text(text)
        }
    }

    private func bar(fraction: Double, time: TimeInterval) -> some View {
        let tokens = ActiveDesign.tokens
        return GeometryReader { geometry in
            let width = geometry.size.width
            let bounds = CGRect(origin: .zero, size: geometry.size)
            let handle = SeekHandle(fraction: fraction, isCurved: diameter != nil, landscape: landscape)
            Group {
                if diameter != nil {
                    SilkMeter(fraction: fraction, landscape: landscape, isHeld: isScrubbing)
                } else if design == .neon {
                    NeonMeter(fraction: fraction)
                } else if design == .aero || design == .milk {
                    StudioMeter(fraction: fraction, isAero: design == .aero, isHeld: isScrubbing)
                } else if design == .blockworld {
                    BlockMeter(fraction: fraction)
                } else if tokens.hasScales {
                    ScaleBar(fraction: fraction, steps: 60, longEvery: 10, isHeld: isScrubbing)
                } else {
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Color.primary.opacity(0.16))
                        Rectangle().fill(.tint).frame(width: width * fraction)
                    }
                    .frame(height: isScrubbing ? tokens.barHeight * 2 : tokens.barHeight)
                    .clipShape(RoundedRectangle(cornerRadius: tokens.hasSquareBars ? 0 : tokens.barHeight, style: .continuous))
                }
            }
            .frame(maxHeight: .infinity)
            .overlay {
                if diameter == nil && design != .aero && design != .milk {
                    RoundedRectangle(cornerRadius: design == .blockworld ? 0 : 8)
                        .fill(.primary)
                        .frame(width: 16, height: 16)
                        .scaleEffect(isScrubbing ? 1.45 : 1)
                        .position(x: fraction * width, y: geometry.size.height / 2)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if isScrubbing { SeekPreview(time: time, handle: handle, bounds: bounds) }
            }
            .modifier(SeekGesture(handle: handle, bounds: bounds, scrub: $scrub))
        }
        .frame(width: diameter, height: diameter ?? 44)
        .animation(reduceMotion ? nil : Motion.snappy, value: isScrubbing)
    }
}

/// One adjustable element for the playback position. `step` moves by seconds.
private struct SeekAccessibility: ViewModifier {
    let label: String
    let value: String
    let step: (TimeInterval) -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(value)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(10)
                case .decrement: step(-10)
                @unknown default: break
                }
            }
    }
}

extension TimeInterval {
    /// "3:07" or "1:02:45".
    var playbackText: String {
        guard self >= 0, let total = Int(exactly: rounded(.towardZero)) else { return "0:00" }
        let hours = total / 3600
        let minutes = total / 60 % 60
        let seconds = String(format: "%02d", total % 60)
        if hours > 0 {
            return "\(hours):" + String(format: "%02d", minutes) + ":" + seconds
        }
        return "\(minutes):" + seconds
    }
}

private struct LiveEnvelope: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var router: AppRouter
    @Environment(\.visualsPaused) private var visualsPaused
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var listener = UUID()

    var body: some View {
        let enabled = router.isPlayerPresented && audio.isPlaying && !visualsPaused && phase == .active && !reduced
            && !ProcessInfo.processInfo.isLowPowerModeEnabled
        // The Neon digits can be shorter than the signal. Keep the row's height even before sampling starts.
        Color.clear
            .frame(maxWidth: 96)
            .frame(height: 14)
            .overlay {
                if enabled {
                    TimelineView(.animation(minimumInterval: 1.0 / 30)) { _ in
                        let levels = audio.graph.signal?.read(at: ProcessInfo.processInfo.systemUptime) ?? .zero
                        SignalBars(levels: levels).fill(.tint)
                    }
                    .onAppear { audio.graph.observeSignal(listener, active: true) }
                    .onDisappear { audio.graph.observeSignal(listener, active: false) }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private struct SignalBars: Shape {
        let levels: SignalEnvelope.Levels
        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            let step = rect.width / CGFloat(SignalEnvelope.Levels.scalarCount)
            for i in 0..<SignalEnvelope.Levels.scalarCount {
                let height = max(1, CGFloat(levels[i]) * rect.height)
                path.addRect(CGRect(x: CGFloat(i) * step, y: (rect.height - height) / 2,
                                    width: step * 0.62, height: height))
            }
            return path
        }
    }
}
