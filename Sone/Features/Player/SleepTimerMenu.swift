import SwiftUI

/// Moon in the header of the queue. A tap shows how long the music may go on: in a menu, or on a ruler in the designs
/// with scales.
struct SleepTimerMenu: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var timer: SleepTimer
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    @State private var isRulerPresented = false

    var body: some View {
        Group {
            if ActiveDesign.tokens.hasScales {
                Button { isRulerPresented = true } label: { icon }
                    .buttonStyle(.pressable)
            } else {
                Menu {
                    Picker(localization[.sleepTimer], selection: $timer.choice) {
                        ForEach(choices, id: \.self) { mode in Text(title(of: mode)).tag(mode) }
                    }
                } label: {
                    icon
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

    private var icon: some View {
        ModeIcon(symbolName: timer.mode == .off ? "moon.zzz" : "moon.zzz.fill", isOn: timer.mode != .off)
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
