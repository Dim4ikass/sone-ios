import SwiftUI

struct StudioPlaybackPanel: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss
    let speed: Bool

    var body: some View {
        StudioScroll {
            HStack(spacing: 8) {
                Text(localization[speed ? .speed : .sleepTimer])
                    .font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                StudioButton(symbol: "chevron.down", title: .done) { dismiss() }
            }
            .padding(.leading, 20).padding(.trailing, 10).padding(.top, 16)
        } content: {
            if speed { StudioSpeed() } else { StudioTimer() }
        }
        .studioPanel()
    }
}

private struct StudioSpeed: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var playback: PlaybackPreferences
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 8) {
                preset(0.8, .speedSlowed)
                preset(1, .speedNormal)
                preset(1.25, .speedSpedUp)
            }
            .animation(reduced ? nil : .easeInOut(duration: 0.16), value: playback.rate)
            Text(localization.speed(playback.rate)).font(.title2.weight(.bold))
                .monospacedDigit().frame(maxWidth: .infinity).accessibilityHidden(true)
            Slider(value: $playback.rate, in: PlaybackSpeed.range, step: PlaybackSpeed.step) {
                Text(localization[.speed])
            }
            .accessibilityValue(localization.speed(playback.rate))
            HintedToggle(title: localization[.speedPitch], hint: localization[.speedPitchHint], isOn: $playback.changesPitch)
        }
        .padding(20)
    }

    private func preset(_ rate: Double, _ name: L10nKey) -> some View {
        let selected = playback.rate == rate
        return Button { playback.rate = rate } label: {
            VStack(spacing: 2) {
                Text(localization.speed(rate)).font(.headline.weight(.bold)).monospacedDigit()
                Text(localization[name]).font(.caption.weight(.medium)).lineLimit(2)
            }
            .foregroundStyle(selected ? Color.black : Color.white)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(selected ? Studio.green : Studio.badge, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct StudioTimer: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var timer: SleepTimer
    @EnvironmentObject private var radio: LiveRadioPlayer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            SleepTimerNote().padding(.horizontal, 20)
            row(.off, localization[.sleepOff])
            if radio.station == nil { row(.endOfTrack, localization[.sleepEndOfTrack]) }
            ForEach(Array(stride(from: 5, through: 90, by: 5)), id: \.self) { minutes in
                row(.countdown(minutes: minutes), String(format: localization[.sleepMinutes], minutes))
            }
        }
        .padding(.vertical, 12)
    }

    private func row(_ mode: SleepTimer.Mode, _ label: String) -> some View {
        let selected = timer.mode == mode
        return Button {
            timer.set(mode)
            dismiss()
        } label: {
            HStack(spacing: 8) {
                Text(label)
                Spacer(minLength: 0)
                if selected { StudioIcon(symbol: "checkmark") }
            }
            .foregroundStyle(selected ? Studio.green : Color.white)
            .padding(.horizontal, 20).frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
