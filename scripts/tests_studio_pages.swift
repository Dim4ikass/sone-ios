import Foundation

@MainActor
func testStudioPages() {
    check(Studio.collapse(-22, by: 56) == 0 && Studio.collapse(0.5, by: 56) == 0.5,
          "Studio: search header follows the first movement but ignores a pull")
    check(Studio.collapse(56, by: 56) == 56 && Studio.collapse(800, by: 56) == 56 &&
          Studio.collapse(800, by: 0) == 0, "Studio: search input stays below the status area")
    let file = Track(id: "a", source: .file(URL(fileURLWithPath: "/sample")), title: "Wind 10",
                     artist: "Группа", duration: 60, coverName: nil)
    let saved = Track(id: "b", source: .online(OnlineReference(site: .deezer, id: "1")), title: "Wind 2",
                      artist: "Группа", duration: 45, coverName: nil)
    let remote = Track(id: "c", source: .online(OnlineReference(site: .deezer, id: "2")), title: "Rain",
                       artist: "Nord", duration: 55, coverName: nil)
    let tracks = [file, saved, remote]
    check(StudioArtistStations.artists(tracks).map(\.id) == ["a", "c"], "Studio: one radio seed per artist")
    let artistSeed = StudioRadioSeed.artist(ArtistLink(name: "Nord", deezerID: 8))
    let trackSeed = StudioRadioSeed.track(saved)
    check(artistSeed.source == .artist(name: "Nord", deezerID: 8) &&
          artistSeed.ordered(tracks) == tracks, "Studio: artist radio preserves the supplied play order")
    check(trackSeed.ordered(tracks).map(\.id) == ["b", "a", "c"] && trackSeed.ordered([saved]).isEmpty,
          "Studio: track radio places its seed first once and rejects empty recommendations")
    check(trackSeed.artist?.name == "Группа" && trackSeed.source == .track(id: "b", title: saved.title, artist: saved.artist),
          "Studio: track station exposes artist and exact queue context")
    let router = AppRouter()
    router.open(.studioRadio(artistSeed))
    router.select(.search)
    let station = RadioStation(id: "test", name: "Test", stream: URL(fileURLWithPath: "/sample"),
                               logo: nil, country: "DE", codec: "mp3", bitrate: 128, tags: [])
    router.open(.studioStation(station))
    router.select(.home)
    check(router[path: .home] == [.studioRadio(artistSeed)] && router[path: .search] == [.studioStation(station)],
          "Studio: generated and live radio retain distinct navigation histories")
    router.select(.home)
    router.select(.search)
    router.select(.search)
    check(router[path: .home].isEmpty && router.isAtFirstScreen, "Studio: retap dismisses both radio detail types")

    let lists = (0..<8).map { LibraryPlaylist(id: String($0), title: "Mix \($0)", entries: []) }
    let album = LibraryAlbum(id: "dämmerung\nnord", title: "Dämmerung", artist: "Nord", trackIDs: ["a"])
    let artist = LibraryArtist(id: "nord", name: "Nord", trackIDs: ["c"])
    let pins = lists.map { StartPin(.playlist($0.id)) }
    let recents = [HomeResumeItem(kind: .playlist("1"), playedAt: 8),
                   HomeResumeItem(kind: .album(album), playedAt: 6)]
    let tiles = StudioShortcut.tiles(pins: pins, resume: recents, playlists: lists, recent: tracks, mixes: [])
    check(tiles.count == 8 && tiles.prefix(6).map(\.id) == pins.prefix(6).map(\.id),
          "Studio: six start pins never grow into eight stored pins")
    check(tiles.suffix(2).map(\.id) == [Pin(album).id, "track\na"] && Set(tiles.map(\.id)).count == 8,
          "Studio: resume deduplication uses type and identity")
    let short = StudioShortcut.tiles(pins: [StartPin(.playlist("gone")), StartPin(.favorites)], resume: [],
                                     playlists: lists, recent: [], mixes: [Mix(kind: .daily, tracks: []),
                                                                         Mix(kind: .weekly, tracks: [file])])
    check(short.map(\.id) == ["favorites", "mix\nweekly"], "Studio: no missing destinations or filler on Home")

    var data = LibrarySnapshot()
    data.playlists = lists
    data.tracks = tracks
    data.downloads = ["b"]
    data.folders = [PlaylistFolder(id: "0", title: "Mix folder")]
    data.favorites = ["a"]
    var subscriptions: [Subscription] = []
    let catalog = StudioCatalog.Snapshot(revision: 1, artists: [artist], albums: [album],
                                         search: SearchIndex(artists: [artist], albums: [album]))
    let selected = [Pin(lists[4]), Pin(album), Pin(artist), Pin(lists[2])]
    func page(_ category: LibraryCategory? = nil, query: String = "", reversed: Bool = false) -> StudioLibraryEntry.Page {
        let request = StudioLibraryEntry.Request(revision: 1, catalog: 1, filter: category, query: query,
                                                 reversed: reversed, pins: selected, subscriptions: subscriptions, language: .en)
        return StudioLibraryEntry.page(request, data: data, catalog: catalog, labels: AppLanguage.en.strings)
    }
    check(page(.artists).entries.isEmpty && page(.albums).entries.isEmpty &&
          !page().entries.contains { $0.filter == .artists || $0.filter == .albums },
          "Studio: a liked track, old pins and stale catalog cannot create subscriptions or album hearts")
    check(SmartPlaylist.allCases == [.top, .forgotten], "Library: only listening-based smart playlists")
    check(!Pin(album).belongs(to: data, subscriptions: []) && !Pin(artist).belongs(to: data, subscriptions: []),
          "Library: hidden pins cannot bypass membership")
    subscriptions = [Subscription(key: "elsewhere", name: "Elsewhere", deezerID: 8, cover: nil)]
    check(page(.artists).entries.map(\.title) == ["Elsewhere"] && page(.albums).entries.isEmpty,
          "Studio: follow without a matching local track")
    subscriptions = [Subscription(key: artist.id, name: artist.name, deezerID: 8, cover: nil)]
    data.likedAlbums[album.id] = album
    check(LibraryArtist.followed(subscriptions, in: [artist]).first?.trackIDs == ["c"],
          "Library: subscriptions reuse matching local tracks")
    check(LibraryAlbum.liked([:], in: [album]).isEmpty && LibraryAlbum.liked(data.likedAlbums, in: [album]) == [album],
          "Library: only explicit album hearts include local albums")
    let mixed = page()
    check(mixed.entries.prefix(4).map(\.id) == selected.map(\.id) &&
          page(reversed: true).entries.prefix(4).map(\.id) == selected.map(\.id), "Studio: pins precede both sort orders")
    check(mixed.queue.isEmpty && Set(mixed.entries.map(\.id)).count == mixed.entries.count,
          "Studio: mixed library has distinct row identities and no track dump")
    check(page(.playlists).entries.count == lists.count + 1 + SmartPlaylist.allCases.count,
          "Studio: playlist filter retains folders and smart lists")
    check(page(.artists).entries.map(\.id) == [Pin(artist).id] &&
          page(.albums, query: "dammerung nord").entries.map(\.id) == [Pin(album).id],
          "Studio: library filters support artist and diacritic-insensitive album search")
    check(page(.downloaded).queue.map(\.id) == ["b", "a"] &&
          page(.downloaded, reversed: true).queue.map(\.id) == ["a", "b"],
          "Studio: natural track order, local and downloaded only")
    check(page(query: "группа wind").queue.count == 2 && page(.downloaded, query: "rain").queue.isEmpty,
          "Studio: local search combines artist and title and honors active filter")
    check(page(.playlists, query: "Mix 7").entries.map(\.id) == [Pin(lists[7]).id],
          "Studio: selected playlist filter excludes other matching types")
}
