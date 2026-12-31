import SwiftUI

struct StudioStationPanel: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: RadioStore
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var localization: LocalizationManager
    let station: RadioStation
    var playerActions: ((StudioSheet) -> Void)?
    var drive: (() -> Void)?

    var body: some View {
        let playing = radio.station?.id == station.id && radio.isActive
        let saved = store.isFavorite(station)
        return StudioScroll {
            StudioActionHeader(title: station.name, subtitle: station.summary) {
                StationLogo(station: station, cornerRadius: Studio.radius, size: .row)
            }
        } content: {
            VStack(spacing: 0) {
                StudioActionRow(symbol: playing ? "pause.fill" : "play.fill", title: playing ? .pause : .play) {
                    radio.play(station)
                    dismiss()
                }
                StudioActionRow(symbol: saved ? "checkmark.circle.fill" : "plus.circle",
                                title: saved ? .radioRemoveFavorite : .radioAddFavorite) {
                    store.toggleFavorite(station)
                    dismiss()
                }
                StudioStartPin(target: .station(station))
                if let playerActions, let drive {
                    StudioPlayerOptions(live: true, present: playerActions, drive: drive)
                }
            }
        }
        .studioPanel()
    }
}

struct StudioStartPin: View {
    @State private var sorting = false
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var pins: StartPinStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var toasts: ToastCenter
    let target: StartPin.Target

    var body: some View {
        let pin = StartPin(target)
        let saved = pins.contains(pin)
        StudioActionRow(symbol: saved ? "pin.slash" : "pin", title: saved ? .unpinFromStart : .pinToStart) {
            dismiss()
            switch pins.toggle(pin) {
            case .pinned: toasts.show(localization[.pinned], symbolName: "pin.fill")
            case .unpinned: toasts.show(localization[.unpinned], symbolName: "pin.slash.fill")
            case .full:
                toasts.show(String(format: localization[.pinLimit], StartPinStore.limit), symbolName: "exclamationmark.circle.fill")
            }
        }
        if saved && pins.pins.count > 1 {
            StudioActionRow(symbol: "line.3.horizontal", title: .sortPins) { sorting = true }
                .accessibilityHint(localization[.home])
                .sheet(isPresented: $sorting) { PinOrder(home: true) }
        }
    }
}
