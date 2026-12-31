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
    @EnvironmentObject private var recommendations: RecommendationStore
    let seeds: [Track]

    static func artists(_ seeds: [Track]) -> [Track] {
        var seen = Set<String>()
        return seeds.prefix(24).filter { track in
            guard let name = track.artist.flatMap(Credits.primary) else { return false }
            return seen.insert(Credits.key(name)).inserted
        }
    }

    @ViewBuilder var body: some View {
        let artists = HomeRadioStation.list(seeds, following: recommendations.subscriptions)
        if !artists.isEmpty {
            StudioShelf(title: .artistRadio) {
                ForEach(artists) { StudioStationCard(station: $0) }
            }
        }
    }
}

struct StudioStationCard: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var toasts: ToastCenter
    @Environment(\.engine) private var audio
    @State private var waiting = false
    let station: HomeRadioStation
    var classic = false

    init(station: HomeRadioStation, classic: Bool = false) {
        self.station = station
        self.classic = classic
    }

    var body: some View {
        let link = station.link
        let name = link.name
        let detail = station.song ?? localization[.following]
        NavigationLink(value: AppRoute.studioRadio(.artist(link))) {
            if classic {
                HomeRadioLabel(station: station, detail: detail)
            } else {
                StudioCard(title: name, detail: detail) {
                    StudioHomePortrait(link: link, address: station.portrait)
                }
            }
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(String(format: localization[.artistRadioTitle], name))
        .accessibilityValue(detail)
        .overlay(alignment: .topTrailing) {
            Button {
                guard let audio, !waiting else { return }
                waiting = true
                Task {
                    await recommendations.startArtistRadio(name: name, deezerID: link.deezerID, audio: audio,
                                                           toasts: toasts, localization: localization)
                    waiting = false
                }
            } label: {
                ZStack {
                    Circle().fill(Studio.background.opacity(0.86)).frame(width: 34, height: 34)
                    if waiting { ProgressView().tint(Color.white) }
                    else { Image(systemName: "dot.radiowaves.left.and.right").font(.subheadline).foregroundStyle(Color.white) }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .padding(.top, classic && design == .scrapbook ? Paper.room.top + Paper.padding : 0)
            .padding(.trailing, classic && design == .scrapbook ? Paper.room.trailing + Paper.padding : 0)
            .accessibilityLabel(localization[.play] + ", " + String(format: localization[.artistRadioTitle], name))
            .disabled(waiting)
        }
    }
}

/// A lazy shelf can construct cards on either side of the viewport. Only visible
/// portraits may start a lookup, and a fast swipe cancels it before it reaches the network.
struct StudioHomePortrait: View {
    nonisolated static let space = "home.radio.viewport"
    @Environment(\.radioViewport) private var viewport
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isActiveTab) private var active
    @Environment(\.visualsPaused) private var paused
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var visible = false
    @State private var loaded: (request: Request, image: UIImage)?

    private struct Request: Equatable {
        let link: ArtistLink
        let address: String?

        func photo() async -> UIImage? {
            let profiles = ArtistProfiles.shared
            let cached = await profiles.cachedArtist(named: link.name, id: link.deezerID)
            let known = cached?.cover ?? address
            if let known, let hit = await Track.picture(known, seed: link.name).localArtwork(.card) {
                return hit
            }
            do { try await Task.sleep(for: .milliseconds(120)) } catch { return nil }
            guard !Task.isCancelled else { return nil }
            return await RequestLimiter.$isBulk.withValue(true) {
                var url = known
                if url == nil {
                    let artist = try? await profiles.artist(named: link.name, id: link.deezerID)
                    url = artist?.cover
                }
                guard let url, !Task.isCancelled else { return nil }
                return await Track.picture(url, seed: link.name).loadArtwork(.card)
            }
        }
    }

    private let request: Request
    private let radius: CGFloat

    init(link: ArtistLink, address: String?, radius: CGFloat = Studio.radius) {
        self.request = Request(link: link, address: address)
        self.radius = radius
    }

    nonisolated static func isVisible(_ frame: CGRect, in viewport: CGSize) -> Bool {
        guard viewport.width > 0, viewport.height > 0, frame.width > 0, frame.height > 0 else { return false }
        return frame.insetBy(dx: frame.width * 0.1, dy: frame.height * 0.1)
            .intersects(CGRect(origin: .zero, size: viewport))
    }

    var body: some View {
        let image = loaded?.request == request ? loaded?.image : nil
        let load = (viewport == nil || visible) && active && !paused && phase == .active
        let size = viewport
        let background = scheme == .dark ? Studio.surface : RGB(0xE0E5EF).color
        background
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill().transition(.opacity)
                } else {
                    ArtistMonogram(name: request.link.name)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .animation(reduced ? nil : Motion.cover, value: image != nil)
            .accessibilityHidden(true)
            .onGeometryChange(for: Bool.self) { proxy in
                guard let size else { return true }
                return Self.isVisible(proxy.frame(in: .named(Self.space)), in: size)
            } action: { visible = $0 }
            .task(id: load ? request : nil, priority: .utility) {
                guard load, image == nil, let found = await request.photo(), !Task.isCancelled else { return }
                loaded = (request, found)
            }
            .onDisappear { loaded = nil }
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
                PlaybackButton {
                    Task { await library.toggle(seed.id) }
                } label: {
                    StudioIcon(symbol: liked ? "checkmark.circle.fill" : "plus.circle")
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(localization[liked ? .unlike : .like])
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
