import SwiftUI

/// The same four groups in every design, including Studio.
struct SoundSection: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var sound: SoundStore

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
            group(.soundGroup) {
                equalizer
                Divider()
                HintedToggle(
                    title: localization[.normalization],
                    hint: localization[.normalizationHint],
                    isOn: $sound.isNormalizationOn
                )
                if sound.hasSaveFailed {
                    Text(localization[.soundSaveFailed]).font(.footnote).foregroundStyle(.secondary)
                }
            }
            group(.studioPlayback) { PlaybackSettings() }
            group(.qualityGroup) { QualitySettings() }
            group(.carGroup) { CarModeSettings() }
        }
    }

    private func group<Content: View>(_ key: L10nKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            Text(localization[key])
                .font(.title3.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: Metrics.margin, content: content)
                .settingsCard()
        }
    }

    private var equalizer: some View {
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
            .frame(minHeight: Metrics.touchTarget)
            .contentShape(ControlShape())
        }
        .buttonStyle(.pressable(haptic: true))
    }
}
