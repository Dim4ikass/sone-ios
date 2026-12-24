import SwiftUI

/// Music without an end, the quality of streams for each kind of network, and downloads.
struct PlaybackSettings: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var playback: PlaybackPreferences

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            HintedToggle(title: localization[.autoplay], hint: localization[.autoplayHint], isOn: $playback.autoplays)
            Divider()
            quality(.qualityWiFi, $playback.wifiQuality)
            quality(.qualityCellular, $playback.cellularQuality)
            Text(localization[.qualityHint]).font(.footnote).foregroundStyle(.secondary)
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
