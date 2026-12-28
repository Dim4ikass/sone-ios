import SwiftUI

/// Slider with its title and value above and an explanation below.
struct ValueSlider: View {
    let title: String
    let valueText: String
    var hint: String? = nil
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step = 0.5
    var compact = false

    /// One mark for each step, as long as the marks do not melt into each other.
    private var marks: Int {
        let steps = Int(((range.upperBound - range.lowerBound) / step).rounded())
        return steps > 60 ? 60 : max(1, steps)
    }

    private var standardSlider: some View {
        VStack(spacing: 6) {
            Slider(value: $value, in: range, step: step) {
                Text(title)
            }
            .accessibilityValue(valueText)
            if ActiveDesign.tokens.hasScales {
                // The knob of the slider stops half of its width before the ends.
                ScaleTicks(steps: marks, longEvery: marks % 6 == 0 ? 6 : 5)
                    .fill(Color.primary.opacity(0.3))
                    .frame(height: 7)
                    .padding(.horizontal, 13)
                    .accessibilityHidden(true)
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(valueText)
                    .font(ActiveDesign.tokens.valueFont)
                    .monospacedDigit()
                    .foregroundStyle(Color.primary.opacity(0.8))
            }
            .accessibilityHidden(true)
            #if os(iOS)
            if compact {
                SoundRail(value: $value, range: range, step: step, label: title, readout: valueText)
                    .frame(height: 38)
            } else {
                standardSlider
            }
            #else
            standardSlider
            #endif
            if let hint {
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Switch with an explanation below its title.
struct HintedToggle: View {
    let title: String
    let hint: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// How one track leads over to the next: without a gap, and with a crossfade of the chosen length.
struct TransitionControls: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var sound: SoundStore

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            HintedToggle(title: localization[.gapless], hint: localization[.gaplessHint], isOn: $sound.isGaplessOn)
            Divider()
            ValueSlider(
                title: localization[.crossfade],
                valueText: sound.crossfade > 0 ? localization.seconds(sound.crossfade) : localization[.off],
                hint: localization[.crossfadeHint],
                value: $sound.crossfade,
                range: PlaybackEnhancements.crossfadeRange,
                step: PlaybackEnhancements.crossfadeStep, compact: true
            )
        }
    }
}
