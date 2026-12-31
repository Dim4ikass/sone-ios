import SwiftUI

struct StudioLiveShelf: View {
    var excluding = Set<String>()
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var stations: RadioStore
    @EnvironmentObject private var pins: StartPinStore

    var body: some View {
        let pinned = pins.pins.compactMap { pin -> RadioStation? in
            if case .station(let station) = pin.target { return station }
            return nil
        }
        let items = (pinned + stations.favorites.prefix(16).filter { candidate in
            !pinned.contains(where: { $0.id == candidate.id })
        }).filter { !excluding.contains(StartPin(.station($0)).id) }
        if items.isEmpty {
            NavigationLink(value: AppRoute.category(.radio)) {
                HStack(spacing: 12) {
                    StudioIcon(symbol: "antenna.radiowaves.left.and.right")
                    Text(localization[.studioLive]).font(.headline.weight(.bold))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Studio.secondary)
                }
                .frame(minHeight: 48)
                .padding(.horizontal, Studio.margin)
            }
            .buttonStyle(.pressable)
        } else {
            StudioShelf(title: .studioLive, route: .category(.radio)) {
                ForEach(items) { station in
                    NavigationLink(value: AppRoute.studioStation(station)) {
                        StudioCard(title: station.name, detail: localization[.studioLive]) {
                            StationLogo(station: station, cornerRadius: 4, size: .card)
                        }
                    }
                    .buttonStyle(.pressable)
                    .studioHold(station: station)
                }
            }
        }
    }
}

struct StudioArtistStations: View {
    let seeds: [Track]

    static func artists(_ seeds: [Track]) -> [Track] {
        var seen = Set<String>()
        return seeds.prefix(24).filter { track in
            guard let name = track.artist.flatMap(Credits.primary) else { return false }
            return seen.insert(Credits.key(name)).inserted
        }
    }

    @ViewBuilder var body: some View {
        let artists = Self.artists(seeds)
        if !artists.isEmpty {
            StudioShelf(title: .artistRadio) {
                ForEach(artists) { track in
                    if let name = track.artist.flatMap(Credits.primary) {
                        StudioStationCard(seed: track, name: name)
                    }
                }
            }
        }
    }
}

private struct StudioStationCard: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var toasts: ToastCenter
    @Environment(\.engine) private var audio
    @State private var waiting = false
    let seed: Track
    let name: String

    var body: some View {
        NavigationLink(value: AppRoute.studioRadio(.artist(ArtistLink(name: name)))) {
            StudioCard(title: name, detail: seed.title) {
                StudioCover(track: seed, size: .card)
            }
        }
        .buttonStyle(.pressable)
        .overlay(alignment: .topTrailing) {
            Button {
                guard let audio, !waiting else { return }
                waiting = true
                Task {
                    await recommendations.startArtistRadio(name: name, deezerID: nil, audio: audio,
                                                           toasts: toasts, localization: localization)
                    waiting = false
                }
            } label: {
                ZStack {
                    Circle().fill(Studio.background.opacity(0.86)).frame(width: 34, height: 34)
                    if waiting { ProgressView() }
                    else { Image(systemName: "dot.radiowaves.left.and.right").font(.subheadline) }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(String(format: localization[.artistRadioTitle], name))
            .disabled(waiting)
        }
    }
}

struct StudioRadioCard: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var toasts: ToastCenter
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.engine) private var audio
    @State private var waiting = false
    let seed: Track

    var body: some View {
        let liked = library.data.favorites.contains(seed.id)
        let name = seed.artist.flatMap(Credits.primary)
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                NavigationLink(value: AppRoute.studioRadio(.track(seed))) {
                    StudioCover(track: seed, size: .card).frame(width: 88, height: 88)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(String(format: localization[.trackRadioTitle], seed.title))
                VStack(alignment: .leading, spacing: 6) {
                    NavigationLink(value: AppRoute.studioRadio(.track(seed))) {
                        Text(String(format: localization[.trackRadioTitle], seed.title))
                            .font(.headline.weight(.bold)).lineLimit(2).multilineTextAlignment(.leading)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.pressable)
                    if let name {
                        NavigationLink(value: AppRoute.artist(ArtistLink(name: name))) {
                            Text(verbatim: name).font(.footnote).foregroundStyle(Studio.secondary).frame(minHeight: 44)
                        }
                        .buttonStyle(.pressable)
                    }
                }
                Spacer(minLength: 0)
                StudioTrackMenuButton(track: seed)
            }
            HStack(spacing: 8) {
                StudioButton(symbol: liked ? "checkmark.circle.fill" : "plus.circle", title: liked ? .unlike : .like) {
                    Task { await library.toggle(seed.id) }
                }
                .foregroundStyle(liked ? Studio.green : Color.white)
                .disabled(library.isBusy)
                Spacer(minLength: 0)
                Button(action: play) {
                    ZStack {
                        Circle().fill(Color.white).frame(width: 32, height: 32)
                        if waiting { ProgressView().tint(Color.black) }
                        else { Image(systemName: "play.fill").font(.footnote).foregroundStyle(Color.black) }
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(String(format: localization[.trackRadioTitle], seed.title))
                .disabled(waiting)
            }
        }
        .padding(Studio.margin)
        .frame(minHeight: 202)
        .background(RGB(0x1F1F1F).color, in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, Studio.margin)
    }

    private func play() {
        guard let audio, !waiting else { return }
        waiting = true
        Task {
            await recommendations.startTrackRadio(seed, audio: audio, toasts: toasts, localization: localization)
            waiting = false
        }
    }
}
