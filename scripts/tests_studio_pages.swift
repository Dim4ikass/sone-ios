import Foundation

@MainActor
func testStudioPages() {
    check(Studio.heroOffset(-22) == -22 && Studio.heroOffset(0.5) == 0.5,
          "Studio: the hero follows a pull and the first scroll movement")
    check(Studio.heroOffset(-80) == -48 && Studio.heroOffset(800) == 250,
          "Studio: large offsets no longer trigger artwork updates")
    let file = Track(id: "a", source: .file(URL(fileURLWithPath: "/sample")), title: "Wind 10",
                     artist: "Группа", duration: 60, coverName: nil)
    let saved = Track(id: "b", source: .online(OnlineReference(site: .deezer, id: "1")), title: "Wind 2",
                      artist: "Группа", duration: 45, coverName: nil)
    let remote = Track(id: "c", source: .online(OnlineReference(site: .deezer, id: "2")), title: "Rain",
                       artist: "Nord", duration: 55, coverName: nil)
    let tracks = [file, saved, remote]
    testLibraryPreferences(tracks)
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
    check(PinStore.moving(lists, from: IndexSet(integer: 1), to: 4).map(\.id).prefix(4) == ["0","2","3","1"],
          "pins: reorder without dropping or copying an item")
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

@MainActor
private func testLibraryPreferences(_ tracks: [Track]) {
    let suite = "sone.test.preferences." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let router = AppRouter(defaults: defaults)
    router.select(.library)
    let fresh = AppRouter(defaults: defaults)
    check(fresh.tab == .library && fresh.isAtFirstScreen && !fresh.isPlayerPresented, "navigation: last tab only")
    let names = ["Ècho", "Élan", "Бетон", "99", "Zebra"] + Array(repeating: "Zulu", count: 15)
    let letters = LibraryLetter.sections(names, key: { $0 }, name: { $0 })
    check(letters.map(\.title) == ["E","Б","#","Z"] && letters.last?.id == "Zebra",
          "index: diacritics, Cyrillic and numbers target the first visible matching item")
    check(LibraryLetter.sections(["a","b"], key: { $0 }, name: { $0 }).isEmpty,
          "index: no rail in short lists")
    let display = LibraryDisplay()
    display.mark("song", visible: true)
    display.toggle()
    check(display.grid && display.target == "song", "library: preserve visible identity when switching layouts")
    let pins = StartPinStore(defaults: defaults)
    pins.show([StartPin(.favorites), StartPin(.playlist("2")), StartPin(.favorites), StartPin(.playlist("3"))])
    pins.move(IndexSet(integer: 2), to: 0)
    check(StartPinStore(defaults: defaults).pins.map(\.id) == ["playlist\n3","favorites","playlist\n2"],
          "home: stable pin order survives a restart and de-duplicates sync input")
    var layout = FeedOrder<StudioShelfKind>()
    layout.reorder(IndexSet(integer: 2), 0)
    layout[shows: .mixes] = false
    layout.save(defaults)
    check(FeedOrder<StudioShelfKind>.load(defaults) == layout && HomeLayout.load(defaults) == HomeLayout(),
          "Studio Home: order and hidden sections survive independently")
    let url = URL(string: "https://example.test")!
    let a = SyncAccount(url: url, profileID: "one", name: "One")
    let b = SyncAccount(url: url, profileID: "two", name: "Two")
    defaults.set(["unclaimed"], forKey: "searchHistory")
    SyncAccount.save(a, to: defaults)
    let store = SearchStore(defaults: defaults)
    check(store.history.queries.isEmpty, "search: old history was never attributed to a connected account")
    store.query = "wind"
    store.remember(tracks[1])
    store.remember()
    let delayed = store.captureSelection()
    check(store.history.art["wind"] == "b", "search: the selected second result survives a second tap callback")
    SyncAccount.save(b, to: defaults)
    store.select(b)
    store.query = "wind"
    delayed(tracks[0])
    check(store.history.queries.isEmpty && store.historyArt.isEmpty && store.library.isEmpty && !store.isSearching,
          "search: no in-memory art or late selections cross into the new account")
    check(SearchStore(defaults: defaults).history.queries.isEmpty, "search: isolation survives restart")
    store.remember(tracks[2])
    store.select(a)
    check(store.history.art["wind"] == "b" && SearchStore(defaults: defaults).history.art["wind"] == "c",
          "search: the same query may have different artwork on two accounts")
    store.forget("wind")
    check(store.history.art.isEmpty && defaults.stringArray(forKey: "searchHistory") == ["unclaimed"],
          "search: removing one item removes its art and leaves old data untouched")
    store.query = "rain"
    store.filter = .artists
    let oldSelection = store.captureSelection()
    store.query = "rainy"
    check(store.filter == .artists, "search: editing a query keeps the active filter")
    store.query = " \n "
    check(store.filter == .all && !store.isSearching, "search: clearing the field resets the filter immediately")
    store.query = "rain"
    oldSelection(tracks[0])
    check(store.history.queries.isEmpty, "search: retyping the same text cannot revive a stale selection")
    store.captureSelection()(tracks[2])
    check(store.history.art["rain"] == "c", "search: the new selection still updates history")
    check(LocalSpelling.matches(["муызка"], words: ["музыка"]) &&
          !LocalSpelling.matches(["abc"], words: ["abd"]) &&
          !LocalSpelling.matches(["wind", "nord"], words: ["wing", "word"]),
          "search: one adjacent transposition, no short or repeated guesses")
    var queue = PlaybackQueue(list: tracks, positions: [2,0,1], current: 0, shuffle: .normal, repeatMode: .off)
    check(queue.following == 2 && queue[2].id == tracks[1].id, "queue: next uses actual shuffle order")
    queue.repeatMode = .all
    check(queue.following == 2, "queue: repeat all still advances")
    queue.repeatMode = .one
    check(queue.following == queue.index && queue.skipTarget == 2, "queue: repeat one preserves manual skip")
}
