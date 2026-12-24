import SwiftUI

/// Slider with its title and value above and an explanation below.
struct ValueSlider: View {
    let title: String
    let valueText: String
    var hint: String? = nil
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step = 0.5

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(valueText)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(Color.primary.opacity(0.8))
            }
            .accessibilityHidden(true)
            Slider(value: $value, in: range, step: step) {
                Text(title)
            }
            .accessibilityValue(valueText)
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

/// How one track leads over to the next: without a gap, or with a crossfade of the chosen length.
struct TransitionControls: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var sound: SoundStore

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            HintedToggle(title: localization[.gapless], hint: localization[.gaplessHint], isOn: $sound.isGaplessOn)
            Divider()
            HintedToggle(title: localization[.crossfade], hint: localization[.crossfadeHint], isOn: $sound.isCrossfadeOn)
            if sound.isCrossfadeOn {
                ValueSlider(
                    title: localization[.crossfadeLength],
                    valueText: localization.seconds(sound.crossfade),
                    value: $sound.crossfade,
                    range: PlaybackEnhancements.crossfadeRange,
                    step: PlaybackEnhancements.crossfadeStep
                )
                .transition(.opacity)
            }
        }
        .animation(Motion.smooth, value: sound.isCrossfadeOn)
    }
}
