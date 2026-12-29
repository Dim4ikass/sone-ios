import SwiftUI

/// Playback behavior, streaming quality and downloads.
struct PlaybackSettings: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var playback: PlaybackPreferences

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            SleepTimerMenu().settingsCard()
            HintedToggle(
                title: localization[.autoplay],
                hint: localization[.autoplayHint],
                isOn: $playback.autoplays
            )
            .settingsCard()
            VStack(alignment: .leading, spacing: Metrics.margin) {
                quality(.qualityWiFi, $playback.wifiQuality)
                quality(.qualityCellular, $playback.cellularQuality)
                Text(localization[.qualityHint]).font(.footnote).foregroundStyle(.secondary)
            }
            .settingsCard()
            HintedToggle(
                title: localization[.downloadsOnlyWiFi],
                hint: localization[.downloadsOnlyWiFiHint],
                isOn: $playback.downloadsOnlyOnWiFi
            )
            .settingsCard()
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
