import SwiftUI

/// Progress bar that follows the finger. The engine seeks once, when the finger lifts.
struct SeekBar: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualsPaused) private var visualsPaused
    @Environment(\.scenePhase) private var scenePhase

    /// Resets itself when the system cancels the gesture.
    @GestureState private var scrub: SeekDrag? = nil

    private var isScrubbing: Bool { scrub != nil }
    /// Edge of the cover slot for the curved rail of Silk portrait, which lies over the whole slot. Nil for a
    /// straight bar.
    let diameter: CGFloat?

    let landscape: Bool

    init(diameter: CGFloat? = nil, landscape: Bool = false) {
        self.landscape = landscape
        self.diameter = diameter
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.1, paused: isScrubbing || !audio.isPlaying || visualsPaused || scenePhase != .active)) { _ in
            let duration = audio.duration
            let time = scrub?.anchor == StudioAnchor(audio.queue) ? (scrub?.fraction ?? 0) * duration : audio.currentTime

            let spoken = SeekAccessibility(label: localization[.playbackPosition],
                                           value: "\(time.playbackText) / \(duration.playbackText)",
                                           step: { audio.seek(to: audio.currentTime + $0) })
            let fraction = duration > 0 ? min(1, time / duration) : 0
            let remaining = "-" + max(0, duration - time).playbackText
            Group {
                if let side = diameter {
                    let arc = SilkArc(side: side, landscape: landscape)
                    bar(fraction: fraction)
                        .overlay {
                            ZStack {
                                stamp(time.playbackText, arc: arc, at: 0)
                                stamp(remaining, arc: arc, at: 1)
                            }
                            .allowsHitTesting(false)
                        }
                } else {
                    VStack(spacing: 2) {
                        bar(fraction: fraction)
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

    private func bar(fraction: Double) -> some View {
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
                    Circle().fill(.primary)
                        .frame(width: 12, height: 12)
                        .scaleEffect(isScrubbing ? 1.4 : 1)
                        .position(x: fraction * width, y: geometry.size.height / 2)
                        .allowsHitTesting(false)
                }
            }
            // Only the playhead can start a seek. The rest of the rail stays available to scrolling.
            .contentShape(handle)
            .gesture(
                DragGesture(minimumDistance: SeekHandle.threshold)
                    .updating($scrub) { value, state, _ in
                        guard !visualsPaused, scenePhase == .active, audio.duration > 0 else { return }
                        let initial = state?.initial ?? handle
                        let anchor = state?.anchor ?? StudioAnchor(audio.queue)
                        guard initial.accepts(value.startLocation, in: bounds),
                              anchor == StudioAnchor(audio.queue) else { return }
                        state = SeekDrag(initial: initial, anchor: anchor,
                                         fraction: initial.position(value.translation, width: width))
                    }
                    .onEnded { value in
                        guard !visualsPaused, scenePhase == .active, let scrub,
                              scrub.initial.accepts(value.startLocation, in: bounds),
                              let time = scrub.time(value.translation, width: width, duration: audio.duration,
                                                    queue: audio.queue) else { return }
                        audio.seek(to: time)
                    }
            )
        }
        .frame(width: diameter, height: diameter ?? 44)
        .animation(reduceMotion ? nil : Motion.snappy, value: isScrubbing)
    }
}

struct SeekDrag: Equatable {
    let initial: SeekHandle
    let anchor: StudioAnchor
    let fraction: Double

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
        guard isFinite else { return "0:00" }
        let total = Int(max(0, self))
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
        Group {
            if enabled {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { _ in
                    let levels = audio.graph.signal?.read(at: ProcessInfo.processInfo.systemUptime) ?? .zero
                    SignalBars(levels: levels).fill(.tint)
                }
                .onAppear { audio.graph.observeSignal(listener, active: true) }
                .onDisappear { audio.graph.observeSignal(listener, active: false) }
            }
        }
        .frame(maxWidth: 96)
        .frame(height: 14)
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
