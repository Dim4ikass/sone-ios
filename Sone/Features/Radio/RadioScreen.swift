import SwiftUI

/// Live radio: Russian and German stations, the most popular first, and the favorites.
struct RadioScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var store: RadioStore

    @State private var attempt = 0

    private struct Request: Equatable {
        let section: RadioSection
        let query: String
        let attempt: Int
    }

    var body: some View {
        ScreenScaffold(title: localization[.radio]) {
            LensPicker(title: localization[.radio], selection: $store.section, items: RadioSection.allCases) {
                localization[$0.titleKey]
            }
            SearchField(text: $store.query, prompt: .radioSearchPrompt)
            list
        }
        .task(id: Request(section: store.section, query: store.query, attempt: attempt)) { await store.load() }
    }

    @ViewBuilder
    private var list: some View {
        let stations = store.stations
        if !stations.isEmpty {
            LazyVStack(spacing: 0) {
                ForEach(stations) { StationRow(station: $0) }
            }
            .listCard()
        } else if store.section == .favorites, store.favorites.isEmpty {
            EmptyStateView(
                symbolName: "star", title: localization[.radioFavoritesEmpty], text: localization[.radioFavoritesEmptyText]
            )
        } else if store.hasFailed, store.section != .favorites {
            EmptyStateView(
                symbolName: "wifi.slash", title: localization[.radioFailed], text: localization[.checkConnection],
                retry: { attempt += 1 }
            )
        } else if store.isLoading {
            LoadingRows()
        } else if !store.query.isEmpty {
            EmptyStateView(
                symbolName: "questionmark.circle", title: localization[.searchEmptyTitle], text: localization[.searchEmptyText]
            )
        }
    }
}

/// A tap plays the station, a second one pauses it.
private struct StationRow: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var radio: LiveRadioPlayer

    let station: RadioStation

    var body: some View {
        let isCurrent = radio.station?.id == station.id
        HStack(spacing: 0) {
            Button { radio.play(station) } label: {
                HStack(spacing: Metrics.gap) {
                    StationLogo(station: station, cornerRadius: Metrics.rowRadius, size: .row)
                        .frame(width: 50, height: 50)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(station.name)
                            .font(.body.weight(.medium))
                            .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                        Text(subtitle(isCurrent: isCurrent))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .contentTransition(.opacity)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    if isCurrent {
                        Image(systemName: "waveform")
                            .symbolEffect(.variableColor.iterative, isActive: radio.state == .playing)
                            .foregroundStyle(.tint)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable(haptic: true))
            .accessibilityAddTraits(isCurrent ? .isSelected : [])
            .contextMenu { StartPinButton(.station(station)) }
            StationStar(station: station)
        }
        .animation(Motion.snappy, value: isCurrent)
    }

    private func subtitle(isCurrent: Bool) -> String {
        if isCurrent, let key = radio.state.messageKey { return localization[key] }
        return station.summary.isEmpty ? localization[.radio] : station.summary
    }
}
