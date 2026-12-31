import SwiftUI

/// One viewport per Home page. Details use the same portrait without a horizontal shelf.
private struct RadioViewportKey: EnvironmentKey {
    static let defaultValue: CGSize? = nil
}

extension EnvironmentValues {
    var radioViewport: CGSize? {
        get { self[RadioViewportKey.self] }
        set { self[RadioViewportKey.self] = newValue }
    }
}

struct ArtistRadioViewport: ViewModifier {
    @State private var size = CGSize.zero

    func body(content: Content) -> some View {
        content
            .environment(\.radioViewport, size)
            .coordinateSpace(.named(StudioHomePortrait.space))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
    }
}

struct HomeRadioStation: Identifiable {
    let id: String
    let link: ArtistLink
    let portrait: String?
    let song: String?

    /// Recent artists keep their order and use followed identities where available.
    /// An artist can have a station before the listener has saved a first song.
    @MainActor static func list(_ seeds: [Track], following: [Subscription]) -> [Self] {
        var result: [Self] = []
        var keys = Set<String>()
        var ids = Set<Int64>()
        func append(_ name: String, _ subscription: Subscription?, song: String?) {
            let key = Credits.key(name)
            guard !key.isEmpty, keys.insert(key).inserted else { return }
            if let id = subscription?.deezerID, !ids.insert(id).inserted { return }
            result.append(Self(id: key, link: ArtistLink(name: name, deezerID: subscription?.deezerID),
                               portrait: subscription?.portraitURL, song: song))
        }
        for track in StudioArtistStations.artists(seeds) {
            guard let name = track.artist.flatMap(Credits.primary) else { continue }
            let key = Credits.key(name)
            append(name, following.first { $0.key == key }, song: track.title)
        }
        for artist in following {
            if result.count >= 24 { break }
            append(artist.name, artist, song: nil)
        }
        return result
    }
}

struct HomeArtistRadio: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var stats: ListeningStatsService

    var body: some View {
        let seeds = stats.recent.isEmpty ? Array(library.tracks.prefix(16)) : stats.recent
        let stations = HomeRadioStation.list(seeds, following: recommendations.subscriptions)
        if !stations.isEmpty {
            SectionView(localization[.artistRadio]) {
                CoverShelf(items: stations) { station in
                    StudioStationCard(station: station, classic: true)
                }
            }
        }
    }
}

struct HomeRadioLabel: View {
    @Environment(\.appDesign) private var design
    let station: HomeRadioStation
    let detail: String

    var body: some View {
        let radius = design == .scrapbook ? Paper.pictureRadius : Metrics.coverRadius
        VStack(alignment: .leading, spacing: 3) {
            StudioHomePortrait(link: station.link, address: station.portrait, radius: radius)
                .frame(width: 142, height: 142)
                .padding(.bottom, 4)
            Text(verbatim: station.link.name).font(.subheadline.weight(.semibold))
                .lineLimit(2, reservesSpace: true)
            Text(verbatim: detail).font(.caption).lineLimit(1, reservesSpace: true)
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(Color.primary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 142, alignment: .topLeading)
        .paperCard(aligned: true)
        .contentShape(Rectangle())
    }
}

/// The shared seed loader supplies both interfaces. Keep the continuous radio source
/// when starting at a particular track, including from filtered or reordered results.
struct HomeRadioPage: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @State private var text = ""
    @State private var order = ListOrder.original
    let seed: StudioRadioSeed
    let songs: [Track]
    let problem: L10nKey?
    let retry: () -> Void

    init(seed: StudioRadioSeed, songs: [Track], problem: L10nKey?, retry: @escaping () -> Void) {
        self.seed = seed
        self.songs = songs
        self.problem = problem
        self.retry = retry
    }

    private var source: RadioSource { seed.source }
    private var title: String {
        if case .artist = seed { return localization[.artistRadio] }
        return localization[.radio]
    }

    var body: some View {
        let visible = order.arrange(songs, matching: text) { (title: $0.title, artist: $0.artist ?? "") }
        ScreenScaffold(title: title) {
            switch seed {
            case .artist(let link): heading(link)
            case .track(let track):
                HStack(spacing: Metrics.margin) {
                    CoverView(track: track, size: .card).frame(width: 96, height: 96)
                        .modifier(PreviewArtwork(art: CoverArt(track), title: track.title))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(seed.title(localization)).font(.title3.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                        if let artist = seed.artist {
                            NavigationLink(value: AppRoute.artist(artist)) {
                                Text(verbatim: artist.name).frame(minHeight: Metrics.touchTarget)
                            }
                            .buttonStyle(.pressable)
                            .accessibilityHint(localization[.goToArtist])
                        }
                    }
                }
            }
            if let problem {
                EmptyStateView(symbolName: "dot.radiowaves.left.and.right", title: title,
                               text: localization[problem], retry: retry)
            } else {
                HStack(spacing: Metrics.gap) {
                    AccentButton(title: localization[.play], symbolName: "play.fill") {
                        if let first = visible.first { StudioCollectionPlayback.play(first, in: visible, using: audio, source: source) }
                    }
                    RoundGlassButton(symbolName: "shuffle", title: localization[.shuffle]) {
                        guard let first = visible.randomElement(), let audio else { return }
                        StudioCollectionPlayback.play(first, in: visible, using: audio, source: source)
                        if audio.queue.shuffle == .off { audio.setShuffle(.normal) }
                    }
                }
                .disabled(visible.isEmpty)
                ListTools(text: $text, order: $order, orders: [.original, .title, .artist])
                if songs.isEmpty {
                    LoadingRows()
                } else if visible.isEmpty {
                    NothingFound()
                } else {
                    rows(visible)
                }
            }
        }
    }

    private func heading(_ link: ArtistLink) -> some View {
        let key = Credits.key(link.name)
        let subscription = recommendations.subscriptions.first { $0.key == key }
        return NavigationLink(value: AppRoute.artist(link)) {
            HStack(spacing: Metrics.margin) {
                StudioHomePortrait(link: link, address: subscription?.portraitURL, radius: Metrics.coverRadius)
                    .frame(width: 96, height: 96)
                Text(verbatim: link.name).font(.title3.weight(.bold)).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityHint(localization[.goToArtist])
    }

    private func rows(_ tracks: [Track]) -> some View {
        let liked = Set(library.data.favorites)
        let downloaded = Set(library.data.downloads)
        return LazyVStack(spacing: 0) {
            ForEach(tracks) { track in
                TrackRow(track: track, queue: tracks, isDownloaded: downloaded.contains(track.id),
                         isLiked: liked.contains(track.id), radioSource: source)
                    .modifier(TrackSwipes(track: track, isLiked: liked.contains(track.id)))
            }
        }
        .listCard()
    }
}
