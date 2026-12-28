import SwiftUI

/// Playback settings use a menu or, in designs with scales, a ruler.
struct SleepTimerMenu: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var timer: SleepTimer
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    @State private var isRulerPresented = false

    var body: some View {
        Group {
            if ActiveDesign.tokens.hasScales {
                Button { isRulerPresented = true } label: { row }
                    .buttonStyle(.pressable)
            } else {
                Menu {
                    Picker(localization[.sleepTimer], selection: $timer.choice) {
                        ForEach(choices, id: \.self) { mode in Text(title(of: mode)).tag(mode) }
                    }
                } label: {
                    row
                }
            }
        }
        .sheet(isPresented: $isRulerPresented) {
            SleepTimerSheet()
                .tint(theme.accent(for: colorScheme))
        }
        .sensoryFeedback(.selection, trigger: timer.mode)
        .accessibilityLabel(localization[.sleepTimer])
        .accessibilityValue(title(of: timer.mode))
    }

    private var row: some View {
        HStack(spacing: Metrics.gap) {
            Label(localization[.sleepTimer], systemImage: timer.mode == .off ? "moon.zzz" : "moon.zzz.fill")
            Spacer(minLength: 0)
            Text(title(of: timer.mode)).foregroundStyle(.secondary)
            Image(systemName: "chevron.up.chevron.down").font(.caption)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    /// The ruler may have set a number of minutes that the menu does not offer.
    private var choices: [SleepTimer.Mode] {
        let common = SleepTimer.Mode.common
        return common.contains(timer.mode) ? common : common + [timer.mode]
    }

    private func title(of mode: SleepTimer.Mode) -> String {
        if let minutes = mode.minutes { return String(format: localization[.sleepMinutes], minutes) }
        return localization[mode == .off ? .sleepOff : .sleepEndOfTrack]
    }
}

/// When the music stops. Takes no room while the timer is off.
struct SleepTimerNote: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var timer: SleepTimer

    var body: some View {
        if let text {
            Label(text, systemImage: "moon.zzz")
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity)
        }
    }

    private var text: String? {
        if timer.mode == .endOfTrack { return localization[.sleepAfterTrack] }
        guard let end = timer.end else { return nil }
        let time = end.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(localization.locale))
        return String(format: localization[.sleepAt], time)
    }
}
