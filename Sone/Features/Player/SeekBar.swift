import SwiftUI

/// Progress bar that follows the finger. The engine seeks once, when the finger lifts.
struct SeekBar: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    /// Resets itself when the system cancels the gesture.
    @GestureState private var scrubFraction: Double? = nil

    private var isScrubbing: Bool { scrubFraction != nil }
    let diameter: CGFloat?

    init(diameter: CGFloat? = nil) {
        self.diameter = diameter
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.1, paused: !audio.isPlaying || scenePhase != .active)) { _ in
            let duration = audio.duration
            let time = scrubFraction.map { $0 * duration } ?? audio.currentTime

            VStack(spacing: 2) {
                bar(fraction: duration > 0 ? min(1, time / duration) : 0)
                HStack {
                    clock(time.playbackText)
                    Spacer()
                    LiveEnvelope()
                    Spacer()
                    clock("-" + max(0, duration - time).playbackText)
                }
                .font(ActiveDesign.tokens.clockFont)
                .monospacedDigit()
                .foregroundStyle(isScrubbing ? .primary : .secondary)
                .padding(.horizontal, diameter == nil ? 0 : 24)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(localization[.playbackPosition])
            .accessibilityValue("\(time.playbackText) / \(duration.playbackText)")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: audio.seek(to: audio.currentTime + 10)
                case .decrement: audio.seek(to: audio.currentTime - 10)
                @unknown default: break
                }
            }
        }
        .sensoryFeedback(.selection, trigger: audio.seekCount)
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
            Group {
                if diameter != nil {
                    SilkMeter(fraction: fraction)
                } else if design == .neon {
                    NeonMeter(fraction: fraction)
                } else if design == .aero || design == .milk {
                    StudioMeter(fraction: fraction, isAero: design == .aero)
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
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($scrubFraction) { value, state, _ in
                        state = position(value.location.x, width: width)
                    }
                    .onEnded { value in
                        audio.seek(to: position(value.location.x, width: width) * audio.duration)
                    }
            )
        }
        .frame(width: diameter, height: diameter.map { $0 * 0.25 } ?? (design.isStudio ? 44 : 32))
        .animation(reduceMotion ? nil : Motion.snappy, value: isScrubbing)
    }

    private func position(_ x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else { return 0 }
        if diameter != nil {
            let sine = min(1, max(-1, 2 * Double(x / width) - 1))
            return min(1, max(0, 0.5 + asin(sine) * 1.5 / .pi))
        }
        return Double(min(1, max(0, x / width)))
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
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var listener = UUID()

    var body: some View {
        let enabled = router.isPlayerPresented && audio.isPlaying && phase == .active && !reduced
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
