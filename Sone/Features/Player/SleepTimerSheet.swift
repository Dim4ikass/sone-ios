import SwiftUI

/// The sleep timer as a ruler with minutes, for the designs with scales. The others have a menu.
struct SleepTimerSheet: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var timer: SleepTimer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Minutes below the finger. Nil while nobody touches the ruler.
    @GestureState private var held: Int? = nil

    private static let limit = 90
    private static let step = 5

    private var minutes: Int { held ?? timer.mode.minutes ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(localization[.sleepTimer])
                .font(.title2.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Text(String(format: localization[.sleepMinutes], minutes))
                .font(.system(size: 52, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(reduceMotion ? nil : Motion.snappy, value: minutes)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            ruler
            LensBar(
                items: [SleepTimer.Mode.off, .endOfTrack],
                selection: timer.mode.minutes == nil ? timer.mode : nil,
                height: Metrics.touchTarget,
                onSelect: { timer.set($0) }
            ) { mode, isMarked in
                Text(localization[mode == .off ? .sleepOff : .sleepEndOfTrack])
                    .font(.subheadline.weight(isMarked ? .semibold : .medium))
                    .foregroundStyle(isMarked ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 6)
            }
            .insetSurface(in: ControlShape())
            SleepTimerNote()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .animation(Motion.smooth, value: timer.mode)
        .sensoryFeedback(.selection, trigger: minutes)
        .presentationDetents([.height(360)])
        .presentationDragIndicator(.visible)
        .glassSheet()
    }

    private var ruler: some View {
        VStack(spacing: 10) {
            GeometryReader { geometry in
                ScaleBar(
                    fraction: Double(minutes) / Double(Self.limit), steps: Self.limit / Self.step * 2, longEvery: 6,
                    height: 26, isHeld: held != nil
                )
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($held) { value, state, _ in
                            state = Self.minutes(at: value.location.x, width: geometry.size.width)
                        }
                        .onEnded { value in set(Self.minutes(at: value.location.x, width: geometry.size.width)) }
                )
            }
            .frame(height: 48)
            HStack {
                ForEach([0, 15, 30, 45, 60, 75, 90], id: \.self) { mark in
                    Text(verbatim: String(mark)).fixedSize().frame(width: 20)
                    if mark < Self.limit { Spacer(minLength: 0) }
                }
            }
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.secondary)
            // The numbers stand in the middle below their marks.
            .padding(.horizontal, -9)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(localization[.sleepTimer])
        .accessibilityValue(String(format: localization[.sleepMinutes], minutes))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: set(min(Self.limit, minutes + Self.step))
            case .decrement: set(max(0, minutes - Self.step))
            @unknown default: break
            }
        }
    }

    private func set(_ minutes: Int) {
        timer.set(minutes == 0 ? .off : .countdown(minutes: minutes))
    }

    private static func minutes(at x: CGFloat, width: CGFloat) -> Int {
        guard width > 0 else { return 0 }
        let place = min(1, max(0, x / width))
        return Int((place * CGFloat(limit / step)).rounded()) * step
    }
}
