import SwiftUI

/// Speed of the music: three presets, a slider, and whether the voices change with it.
struct SpeedSheet: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var playback: PlaybackPreferences

    private struct Preset: Hashable {
        let rate: Double
        let titleKey: L10nKey
    }

    private static let presets = [
        Preset(rate: 0.8, titleKey: .speedSlowed),
        Preset(rate: 1, titleKey: .speedNormal),
        Preset(rate: 1.25, titleKey: .speedSpedUp)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(localization[.speed])
                .font(.title2.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            LensBar(
                items: Self.presets,
                selection: Self.presets.first { $0.rate == playback.rate },
                height: 60,
                onSelect: { playback.rate = $0.rate }
            ) { preset, isMarked in
                VStack(spacing: 2) {
                    Text(localization.speed(preset.rate))
                        .font(.headline)
                        .monospacedDigit()
                    Text(localization[preset.titleKey])
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(isMarked ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            .insetSurface(in: ControlShape())
            ValueSlider(
                title: localization[.speed],
                valueText: localization.speed(playback.rate),
                value: $playback.rate,
                range: PlaybackSpeed.range,
                step: PlaybackSpeed.step
            )
            HintedToggle(
                title: localization[.speedPitch], hint: localization[.speedPitchHint], isOn: $playback.changesPitch
            )
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .glassSheet()
    }
}
