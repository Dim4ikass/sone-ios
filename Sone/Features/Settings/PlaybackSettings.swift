import SwiftUI

struct PlaybackSettings: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var playback: PlaybackPreferences
    @EnvironmentObject private var sound: SoundStore

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            HintedToggle(
                title: localization[.autoplay],
                hint: localization[.autoplayHint],
                isOn: $playback.autoplays
            )
            Divider()
            SleepTimerMenu()
            Divider()
            Text(localization[.transitionGroup]).font(.headline).accessibilityAddTraits(.isHeader)
            TransitionControls()
            if sound.crossfade > 0 { CrossfadeCurvePicker() }
            Divider()
            VStack(alignment: .leading, spacing: Metrics.gap) {
                Text(localization[.speed]).font(.headline).accessibilityAddTraits(.isHeader)
                SpeedControls()
            }
            .padding(Metrics.gap)
            .insetSurface(in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        }
    }
}

struct QualitySettings: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var playback: PlaybackPreferences

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            quality(.qualityWiFi, $playback.wifiQuality)
            Divider()
            quality(.qualityCellular, $playback.cellularQuality)
            Divider()
            HintedToggle(
                title: localization[.cellularPrefetch],
                hint: localization[.cellularPrefetchHint],
                isOn: $playback.cellularPrefetch
            )
            Divider()
            HintedToggle(
                title: localization[.downloadsOnlyWiFi],
                hint: localization[.downloadsOnlyWiFiHint],
                isOn: $playback.downloadsOnlyOnWiFi
            )
        }
    }

    private func quality(_ title: L10nKey, _ selection: Binding<StreamQuality>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(localization[title])
            LensPicker(title: localization[title], selection: selection, items: Array(StreamQuality.allCases)) {
                localization[$0.titleKey]
            }
        }
    }
}
