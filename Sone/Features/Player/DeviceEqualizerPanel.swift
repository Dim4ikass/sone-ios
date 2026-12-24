import SwiftUI

extension OutputInfo {
    var symbolName: String {
        switch kind {
        case .speaker: return "iphone"
        case .headphones: return "headphones"
        case .wireless: return "airplayaudio"
        }
    }
}

/// The device that the equalizer shapes now, and the switch for a sound of its own on every device.
struct DeviceEqualizerPanel: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var sound: SoundStore

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            HStack(spacing: Metrics.gap) {
                Image(systemName: audio.outputInfo.symbolName)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 30)
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 2) {
                    Text(localization[.activeDevice]).font(.footnote).foregroundStyle(.secondary)
                    Text(name).font(.headline).lineLimit(1).contentTransition(.opacity)
                }
            }
            .accessibilityElement(children: .combine)
            Divider()
            HintedToggle(
                title: localization[.deviceEqualizer],
                hint: localization[.deviceEqualizerHint],
                isOn: $sound.usesDeviceEqualizers
            )
            if radio.station != nil {
                Label(localization[.radioSoundHint], systemImage: "antenna.radiowaves.left.and.right")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(Metrics.margin)
        .glassPanel()
        .animation(Motion.snappy, value: audio.outputInfo)
    }

    /// The system names the speaker in the language of the iPhone, not in the one of the app.
    private var name: String {
        let output = audio.outputInfo
        return output.kind == .speaker ? localization[.deviceSpeaker] : output.name ?? localization[.output]
    }
}
