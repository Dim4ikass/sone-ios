import SwiftUI

/// Equalizer, loudness, crossfade, how much of the internet the music may use, and the driving mode.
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
                .insetSurface(in: ControlShape())
                .contentShape(ControlShape())
            }
            .buttonStyle(.pressable(haptic: true))

            HintedToggle(
                title: localization[.normalization],
                hint: localization[.normalizationHint],
                isOn: $sound.isNormalizationOn
            )
            Divider()
            TransitionControls()
            CrossfadeCurvePicker()
            Divider()
            PlaybackSettings()
            Divider()
            CarModeSettings()
            if sound.hasSaveFailed {
                Text(localization[.soundSaveFailed]).font(.footnote).foregroundStyle(Color.primary.opacity(0.82))
            }
        }
    }
}
