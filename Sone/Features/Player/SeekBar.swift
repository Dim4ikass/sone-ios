import SwiftUI

/// Progress bar that follows the finger. The engine seeks once, when the finger lifts.
struct SeekBar: View {
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var scrub: SeekDrag?

    private var isScrubbing: Bool { scrub?.preview(in: audio.queue) != nil }
    /// The square shared with the Silk record and the endpoint clocks.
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
            VStack(spacing: 2) {
                if let diameter {
                    bar(fraction: fraction, time: time)
                        .overlay {
                            endpointClocks(diameter, elapsed: time.playbackText, remaining: remaining)
                                .allowsHitTesting(false)
                        }
                } else {
                    bar(fraction: fraction, time: time)
                    HStack(spacing: 4) {
                        clock(time.playbackText)
                        Spacer(minLength: 0)
                        if design != .neon {
                            LiveEnvelope()
                            Spacer(minLength: 0)
                        }
                        clock(remaining)
                    }
                    .allowsHitTesting(false)
                }
            }
            .modifier(spoken)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: isScrubbing) { _, active in active }
    }

    private func endpointClocks(_ side: CGFloat, elapsed: String, remaining: String) -> some View {
        let arc = SilkArc(side: side, landscape: landscape)
        let start = arc.point(0)
        let width = min(side / 2, remaining.count > 6 ? 78.0 : 52.0)
        let end = arc.remainingClock(side: side, width: width)
        return ZStack {
            clock(elapsed).frame(width: width)
                .position(x: max(width / 2, start.x), y: start.y + 24)
            clock(remaining).frame(width: width)
                .position(x: end.x, y: end.y)
        }
    }

    private func clock(_ text: String) -> some View {
        let paper = design == .scrapbook
        let dark = scheme == .dark
        let edge = dark ? Color.black : Color.white
        return ViewThatFits(in: .horizontal) {
            if design == .neon { LEDClock(text: text) }
            Text(text)
                .font(paper || diameter != nil ? .footnote.weight(.semibold) : ActiveDesign.tokens.clockFont)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .foregroundStyle(dark ? Color.white : Color.black)
        .shadow(color: edge.opacity(0.85), radius: 2, y: 1)
        .padding(.horizontal, paper ? 0 : 6)
        .padding(.vertical, 3)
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
                // The curved rail previews time in the unobstructed row below the finger.
                if isScrubbing && diameter == nil { SeekPreview(time: time, handle: handle, bounds: bounds) }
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

struct LiveEnvelope: View {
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
