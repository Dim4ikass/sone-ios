import SwiftUI

/// A shortcut can be recent without becoming a seventh synced pin.
enum StudioShortcut: Identifiable {
    case favorites, playlist(LibraryPlaylist), station(RadioStation), album(LibraryAlbum), mix(Mix), track(Track)

    var id: String {
        switch self {
        case .favorites: return StartPin(.favorites).id
        case .playlist(let list): return Pin(list).id
        case .album(let album): return Pin(album).id
        case .station(let station): return StartPin(.station(station)).id
        case .mix(let mix): return "mix\n" + mix.id.rawValue
        case .track(let track): return "track\n" + track.id
        }
    }

    static func tiles(pins: [StartPin], resume: [HomeResumeItem], playlists: [LibraryPlaylist],
                      recent: [Track], mixes: [Mix]) -> [Self] {
        var seen = Set<String>(), result: [Self] = []
        func add(_ item: Self) {
            if result.count < 8, seen.insert(item.id).inserted { result.append(item) }
        }
        func playlist(_ id: String) {
            if let list = playlists.first(where: { $0.id == id }) { add(.playlist(list)) }
        }
        for pin in pins.prefix(StartPinStore.limit) {
            switch pin.target {
            case .favorites: add(.favorites)
            case .playlist(let id): playlist(id)
            case .station(let station): add(.station(station))
            }
        }
        for item in resume.prefix(8) {
            switch item.kind {
            case .playlist(let id): playlist(id)
            case .album(let album): add(.album(album))
            }
        }
        for track in recent.prefix(2) { add(.track(track)) }
        for mix in mixes where !mix.tracks.isEmpty { add(.mix(mix)) }
        for track in recent.prefix(8) { add(.track(track)) }
        return result
    }
}

struct StudioHome: View {
    enum Section: Hashable, CaseIterable { case all, music, following, playlists }

    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var stats: ListeningStatsService
    @EnvironmentObject private var history: PlayHistory
    @State private var loadedHistory: Int?
    @EnvironmentObject private var pins: StartPinStore
    @EnvironmentObject private var catalog: StudioCatalog
    @Environment(\.visualsPaused) private var paused
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var section = Section.music
    @State private var layout = FeedOrder<StudioShelfKind>.load()
    @State private var editing = false
    @State private var change = 0
    @ObservedObject private var resume = HomeResumeStore.shared
    let jump: Int

    init(jump: Int) { self.jump = jump }

    private var active: Bool { !paused && phase == .active && router.isAtFirstScreen }
    private var follows: Bool { !recommendations.subscriptions.isEmpty }
    private var playlists: [LibraryPlaylist] { library.data.playlists }

    var body: some View {
        StudioScroll(jump: jump + change, placement: .tab) {
            HStack(spacing: 6) {
                StudioAvatar()
                StudioHomeFilters(section: $section)
            }
            .padding(.leading, 10)
            .padding(.top, 8)
        } content: {
            LazyVStack(alignment: .leading, spacing: 16) {
                if section == .music || section == .all {
                    music
                    Button { editing = true } label: {
                        Label(localization[.editHome], systemImage: "slider.horizontal.3")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.pressable)
                }
                if section == .following { StudioFollowingShelves() }
                if section == .playlists {
                    if playlists.isEmpty {
                        StudioPill(title: .createPlaylist, selected: true) { router.quickAdd = .create }
                            .padding(.horizontal, Studio.margin)
                    } else { StudioPlaylistShelf(all: true) }
                }
                if section == .following && !follows {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(localization[.followHint]).foregroundStyle(Studio.secondary)
                        StudioPill(title: .search, selected: true) { router.select(.search) }
                    }
                    .padding(Studio.margin)
                }
            }
            .padding(.top, 4)
            .padding(.bottom, 20)
            .phaseAnimator([false, true], trigger: section) { feed, entering in
                feed.offset(y: entering && !reduced ? 6 : 0)
            } animation: { entering in
                entering || reduced ? nil : Motion.tab
            }
        }
        .modifier(ArtistRadioViewport())
        .environment(\.homeStatusClearance, true)
        .modifier(HomeArt(enabled: active && (section == .music || section == .all)))
        .onChange(of: section) { _, _ in change += 1 }
        .task(id: active ? history.revision : nil) {
            let revision = history.revision
            guard active, loadedHistory != revision else { return }
            await resume.load()
            if !Task.isCancelled { await stats.loadRecent() }
            if !Task.isCancelled { loadedHistory = revision }
        }
        .refreshable { await refresh() }
        .sheet(isPresented: $editing) { HomeLayoutEditor(layout: $layout) }
    }

    private func refresh() async {
        guard active else { return }
        library.retryCovers()
        await resume.load()
        await stats.loadRecent()
        await recommendations.refresh(force: true)
    }

    @ViewBuilder private func shortcuts(_ tiles: [StudioShortcut]) -> some View {
        if !tiles.isEmpty {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                ForEach(tiles) { StudioHomeTile(tile: $0) }
            }
            .padding(.horizontal, Studio.margin)
        }
    }

    @ViewBuilder private var music: some View {
        let seeds = stats.recent.isEmpty ? Array(library.tracks.prefix(16)) : stats.recent
        let tiles = layout[shows: .pins] ? StudioShortcut.tiles(pins: pins.pins, resume: resume.items, playlists: playlists,
                                                               recent: stats.recent, mixes: []) : []
        let used = Set(tiles.map(\.id))
        let mixes = recommendations.mixes.filter { !$0.tracks.isEmpty }
        let recent = seeds.filter { !used.contains("track\n" + $0.id) }
        let lists = playlists.filter { !used.contains(Pin($0).id) }
        let albums = (catalog.snapshot?.albums ?? []).filter { !used.contains(Pin($0).id) }
        ForEach(layout.visible, id: \.self) { part in
            switch part {
            case .pins: shortcuts(tiles)
            case .live: if section == .all { StudioLiveShelf(excluding: used) }
            case .following: if section == .all { StudioFollowingShelves() }
            case .artists: StudioArtistStations(seeds: seeds)
            case .mixes: if !mixes.isEmpty { mixShelf(mixes) }
            case .recent:
                if !recent.isEmpty {
                    StudioTrackShelf(title: stats.recent.isEmpty ? .categorySongs : .recents,
                                     route: stats.recent.isEmpty ? .category(.songs) : .recents, tracks: recent, small: true)
                }
            case .playlists: if !lists.isEmpty { StudioPlaylistShelf(all: false, items: lists) }
            case .favorites:
                if let mix = mixes.first(where: { $0.kind == .forYou }) {
                    StudioTrackShelf(title: .studioForYou, route: .mix(mix.kind), tracks: mix.tracks)
                }
            case .radio: if let seed = seeds.first { StudioRadioCard(seed: seed) }
            case .albums: if !albums.isEmpty && !library.data.likedAlbums.isEmpty { albumShelf(albums) }
            }
        }
        if seeds.isEmpty && playlists.isEmpty && mixes.isEmpty && library.data.likedAlbums.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(localization[.libraryEmptyTitle]).font(.headline.weight(.bold))
                Text(localization[.libraryEmptyText]).foregroundStyle(Studio.secondary)
                Button(localization[.quickAdd]) { router.quickAdd = .menu }.frame(minHeight: 44)
            }
            .padding(Studio.margin)
        }
    }

    private func mixShelf(_ mixes: [Mix]) -> some View {
            StudioShelf(title: .mixes) {
                ForEach(mixes) { mix in
                    NavigationLink(value: AppRoute.mix(mix.kind)) {
                        StudioCard(title: mix.kind.displayName(localization, in: recommendations.mixes),
                                   detail: mix.tracks.prefix(3).compactMap(\.artist).joined(separator: ", ")) {
                            ArtCover(art: CoverArt(collageOf: mix.tracks), cornerRadius: 4, size: .card)
                        }
                    }
                    .buttonStyle(.pressable)
                }
            }
    }

    private func albumShelf(_ albums: [LibraryAlbum]) -> some View {
            StudioShelf(title: .studioAlbums) {
                ForEach(Array(albums.prefix(16))) { album in
                    NavigationLink(value: album.route) {
                        StudioCard(title: album.title, detail: album.artist) {
                            ArtCover(art: CoverArt(library.picture(of: album)), cornerRadius: 4, size: .card)
                        }
                    }
                    .buttonStyle(.pressable)
                    .studioHold(album: album)
                }
            }
    }
}

private struct StudioHomeTile: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var stats: ListeningStatsService
    @Environment(\.engine) private var audio
    let tile: StudioShortcut

    @ViewBuilder var body: some View {
        Group {
            switch tile {
            case .favorites:
                NavigationLink(value: AppRoute.category(.favorites)) {
                    card(localization[.favorites]) { StudioFavoriteArt() }
                }
                .contextMenu { StartPinButton(.favorites) }
            case .playlist(let list):
                NavigationLink(value: AppRoute.playlist(list.id)) {
                    card(list.title) { StudioPlaylistArt(list: list, radius: 0) }
                }
                .studioHold(list: list)
            case .station(let station):
                NavigationLink(value: AppRoute.studioStation(station)) {
                    card(station.name) { StationLogo(station: station, cornerRadius: 0, size: .row) }
                }
                .studioHold(station: station)
            case .album(let album):
                NavigationLink(value: album.route) {
                    card(album.title) { ArtCover(art: CoverArt(library.picture(of: album)), cornerRadius: 0, size: .row) }
                }
                .studioHold(album: album)
            case .mix(let mix):
                NavigationLink(value: AppRoute.mix(mix.kind)) {
                    card(mix.kind.displayName(localization, in: recommendations.mixes)) {
                        ArtCover(art: CoverArt(collageOf: mix.tracks), cornerRadius: 0, size: .row)
                    }
                }
            case .track(let song):
                Button { audio?.play(song, in: stats.recent) } label: {
                    card(song.title) { StudioCover(track: song).modifier(PlayingMark(track: song)) }
                }
                .studioHold(track: song)
            }
        }
        .buttonStyle(.pressable)
    }

    private func card<Art: View>(_ title: String, @ViewBuilder art: () -> Art) -> some View {
        HStack(spacing: 8) {
            art().frame(width: 48, height: 48)
            Text(verbatim: title).font(.footnote.weight(.semibold))
                .lineLimit(2).minimumScaleFactor(0.9).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .background { Studio.surface }
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}
