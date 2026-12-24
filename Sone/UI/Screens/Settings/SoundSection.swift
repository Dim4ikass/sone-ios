import SwiftUI

/// Equalizer, loudness and crossfade.
struct SoundSection: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var sound: SoundStore

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            NavigationLink(value: AppRoute.equalizer) {
                HStack(spacing: Metrics.gap) {
                    Label(localization[.equalizer], systemImage: "slider.vertical.3")
                    Spacer(minLength: 0)
                    Text(localization[sound.equalizer.isEnabled ? sound.equalizer.preset.titleKey : .off])
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .padding(.horizontal, Metrics.margin)
                .frame(minHeight: 50)
                .insetSurface(in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.pressable(haptic: true))

            HintedToggle(
                title: localization[.normalization],
                hint: localization[.normalizationHint],
                isOn: $sound.isNormalizationOn
            )
            Divider()
            ValueSlider(
                title: localization[.crossfade],
                valueText: localization.seconds(sound.enhancements.crossfade),
                hint: localization[.crossfadeHint],
                value: $sound.crossfade,
                range: PlaybackEnhancements.crossfadeRange
            )
            if sound.hasSaveFailed {
                Text(localization[.soundSaveFailed]).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
