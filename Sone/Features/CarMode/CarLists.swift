import SwiftUI

enum CarList: CaseIterable {
    case playlists, favorites, radio

    var titleKey: L10nKey {
        switch self {
        case .playlists: return .playlists
        case .favorites: return .favorites
        case .radio: return .radio
        }
    }

    var symbolName: String {
        switch self {
        case .playlists: return "music.note.list"
        case .favorites: return "heart.fill"
        case .radio: return "antenna.radiowaves.left.and.right"
        }
    }
}

/// The lists of the driving mode, with nothing to configure: one tap plays and leads back to the player.
struct CarListView: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var stations: RadioStore

    let list: CarList
    let onPlay: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localization[list.titleKey])
                .font(.system(size: 34, weight: .heavy))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                LazyVStack(spacing: 10) {
                    switch list {
                    case .playlists: playlists
                    case .favorites: favorites
                    case .radio: radioRows
                    }
                }
                .padding(.bottom, 12)
            }
            .sheetScrollEdges()
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: list) { if list == .radio { await stations.loadForCar() } }
    }

    @ViewBuilder
    private var playlists: some View {
        let lists = library.data.playlists.filter { !$0.entries.isEmpty }
        if lists.isEmpty { note(.categoryEmpty) }
        ForEach(lists) { item in
            CarRow(
                title: item.title, subtitle: String(format: localization[.trackCount], item.entries.count),
                isCurrent: radio.station == nil && audio.currentTrack?.playlistID == item.id,
                action: { play(library.queue(item.entries.map(\.trackID), playlistID: item.id)) },
                picture: { ArtCover(art: library.art(of: item), cornerRadius: Metrics.rowRadius, size: .row) }
            )
        }
    }

    @ViewBuilder
    private var favorites: some View {
        let queue = library.queue(library.data.favorites)
        if queue.isEmpty { note(.categoryEmpty) }
        ForEach(queue) { track in
            CarRow(
                title: localization.title(of: track), subtitle: localization.artist(of: track),
                isCurrent: radio.station == nil && audio.currentTrack?.id == track.id,
                action: { play(queue, from: track) },
                picture: { CoverView(track: track, cornerRadius: Metrics.rowRadius, size: .row) }
            )
        }
    }

    @ViewBuilder
    private var radioRows: some View {
        let all = stations.carStations
        if all.isEmpty {
            if stations.isLoading {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
            } else {
                note(.radioFailed)
            }
        }
        ForEach(all) { station in
            CarRow(
                title: station.name, subtitle: station.summary, isCurrent: radio.station?.id == station.id,
                action: {
                    // A second tap on the station must not pause it here.
                    if radio.station?.id == station.id { radio.resume() } else { radio.play(station) }
                    onPlay()
                },
                picture: { StationLogo(station: station, cornerRadius: Metrics.rowRadius, size: .row) }
            )
        }
    }

    private func note(_ key: L10nKey) -> some View {
        Text(localization[key])
            .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(CarStyle.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 20)
    }

    private func play(_ queue: [Track], from track: Track? = nil) {
        guard let first = track ?? queue.first else { return }
        audio.play(first, in: queue)
        onPlay()
    }
}

extension RadioStore {
    /// The favorites first, then the popular ones of the country that was chosen last.
    var carStations: [RadioStation] {
        favorites + (section == .favorites ? [] : stations.filter { !isFavorite($0) })
    }

    /// The words of an old search would hide stations, and here is no field to delete them.
    func loadForCar() async {
        if !query.isEmpty { query = "" }
        if section == .favorites, favorites.isEmpty { section = .russian }
        await load()
    }
}
