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
                .frame(minHeight: 32)
                .contentShape(ControlShape())
            }
            .buttonStyle(.pressable(haptic: true))
            .settingsCard()

            HintedToggle(
                title: localization[.normalization],
                hint: localization[.normalizationHint],
                isOn: $sound.isNormalizationOn
            )
            .settingsCard()
            VStack(alignment: .leading, spacing: Metrics.gap) {
                TransitionControls()
                CrossfadeCurvePicker()
            }
            .settingsCard()
            PlaybackSettings()
            CarModeSettings().settingsCard()
            if sound.hasSaveFailed {
                Text(localization[.soundSaveFailed]).font(.footnote).foregroundStyle(Color.primary.opacity(0.82))
            }
        }
    }
}
