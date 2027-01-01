// What the search, the lists and the swipes decide, without their views. Built and started together with tests.swift.
import Foundation

@MainActor
func testInterface() {
    testInterfaceChoice()
    testSharedNavigation()
    testHomeLayout()
    testHomeRadio()
    testStudio()
    testStudioPages()
    testStudioDetails()
    testSettingsPages()
    testStudioTransfer()
    testSongChoice()
    testChosenOrder()
    testHeadphoneRoutes()
    testSearchHistory()
    testListSearch()
    testSearchFilters()
    testRowSwipe()
}

private func testHomeLayout() {
    check(HomeStatusCutouts.regions(width: 390, top: 0).isEmpty, "home: no extra inset in a parent that consumes the status area")
    let signal = HomeStatusCutouts.regions(width: 393, top: 59).last
    check((signal?.minX ?? 393) <= 273 && (signal?.maxX ?? 0) >= 379,
          "home: leave room for the first cellular bar and the curved mask corners")
    for (width, top): (CGFloat, CGFloat) in [(320, 20), (375, 44), (393, 59), (430, 62)] {
        let areas = HomeStatusCutouts.regions(width: width, top: top)
        let status = CGRect(x: 0, y: 0, width: width, height: top)
        check(areas.count == (top == 20 ? 3 : 2) && areas.allSatisfy { status.contains($0) },
              "home: clock and indicators stay inside the status area")
        check(zip(areas, areas.dropFirst()).allSatisfy { $0.maxX < $1.minX },
              "home: the wallpaper is revealed only under separate groups of status icons")
        let centre = CGPoint(x: width / 2, y: top / 2)
        check(areas.contains { $0.contains(centre) } == (top == 20), "home: only legacy iPhones have a centre clock")
    }

    check(StudioCard<StudioCover>.side(in: 320, small: false) == 132 &&
          StudioCard<StudioCover>.side(in: 375, small: false) == 138.75 &&
          StudioCard<StudioCover>.side(in: 640, small: false) == 180, "home: one bounded square size for artists and mixes")
    let viewport = CGSize(width: 390, height: 720)
    let card = CGRect(x: 16, y: 180, width: 144, height: 144)
    check(StudioHomePortrait.isVisible(card, in: viewport) &&
          StudioHomePortrait.isVisible(card.offsetBy(dx: 300, dy: 0), in: viewport),
          "home: visible and partly visible portraits can load")
    check(!StudioHomePortrait.isVisible(card, in: .zero) &&
          !StudioHomePortrait.isVisible(card.offsetBy(dx: 370, dy: 0), in: viewport) &&
          !StudioHomePortrait.isVisible(card.offsetBy(dx: -165, dy: 0), in: viewport) &&
          !StudioHomePortrait.isVisible(card.offsetBy(dx: 0, dy: 550), in: viewport) &&
          !StudioHomePortrait.isVisible(card.offsetBy(dx: 0, dy: -325), in: viewport),
          "home: no requests before layout, beyond the viewport or just peeking in")
    let album = Subscription(key: "a", name: "A", deezerID: 1, cover: "https://cdn-images.dzcdn.net/images/cover/test/250.jpg")
    let artist = Subscription(key: "a", name: "A", deezerID: 1, cover: "https://cdn-images.dzcdn.net/images/artist/test/250.jpg")
    check(album.portraitURL == nil && artist.portraitURL == artist.cover, "home: never reuse an album cover as an artist portrait")
}

@MainActor
private func testHomeRadio() {
    let suite = "sone.tests.home-radio." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let saved = ["recent", "pins", "resume", "charts", "finds", "mixes", "releases"]
    defaults.set(saved, forKey: "home.order")
    defaults.set(["resume", "mixes"], forKey: "home.hidden")
    var layout = HomeLayout.load(defaults)
    check(layout.order.filter { $0 != .artists }.map(\.rawValue) == saved &&
          layout.visible.contains(.artists) && layout.hidden == [.resume, .mixes],
          "home radio: insertion preserves the custom section order and hidden sections")
    layout[shows: .artists] = false
    layout.reorder(IndexSet(integer: 3), 0)
    layout.save(defaults)
    check(HomeLayout.load(defaults) == layout && FeedOrder<StudioShelfKind>.load(defaults)[shows: .artists],
          "home radio: separate visibility and custom position survive a reload")

    let url = "https://cdn-images.dzcdn.net/images/artist/test/250.jpg"
    let subscription = Subscription(key: "iris", name: "Iris", deezerID: 8, cover: url)
    let followed = Subscription(key: "violet", name: "Violet", deezerID: 9, cover: nil)
    let stations = HomeRadioStation.list([track("a", "Iris"), track("b", "IRIS"), track("c", nil)],
                                         following: [subscription, followed])
    check(stations.map(\.link.deezerID) == [8, 9] && stations.first?.portrait == url &&
          stations.last?.song == nil, "home radio: deduplicate seeds, reuse portraits and add followed artists")
    check(HomeRadioStation.list([], following: [followed]).first?.link.name == "Violet",
          "home radio: followed artists also work before the first local play")

    for language: AppLanguage in [.en, .de, .ru] {
        let labels = language.strings
        let request = StudioLibraryEntry.Request(revision: 1, catalog: nil, filter: nil, query: "",
                                                 reversed: false, pins: [], subscriptions: [], language: language)
        let page = StudioLibraryEntry.page(request, data: LibrarySnapshot(), catalog: nil, labels: labels)
        for list in SmartPlaylist.allCases {
            check(page.entries.contains {
                if case .smart(let item) = $0.target { return item == list && $0.title == labels[list.titleKey] }
                return false
            }, "Studio: each localized smart playlist is visible without filters or tracks")
        }
    }
}

@MainActor
private func testSharedNavigation() {
    let router = AppRouter()
    check(router.acceptsTabSwipe, "navigation: tab swipe starts on a root screen")
    router.isPlayerPresented = true
    check(!router.acceptsTabSwipe, "navigation: the player owns horizontal gestures while opening")
    router.isPlayerPresented = false
    router.quickAdd = .menu
    check(!router.acceptsTabSwipe, "navigation: a modal keeps horizontal input")
    router.quickAdd = nil
    router[path: .library] = [.playlist("test"), .settings(.language)]
    router.select(.library)
    check(!router.acceptsTabSwipe, "navigation: details reserve the system back gesture")
    router.closeSettings(.language)
    router.closeSettings(.language)
    check(router[path: .library] == [.playlist("test")], "navigation: retained tab settings pop once")
    router.openMenuScreen(.settings(.playback))
    router.open(.equalizer)
    router.closeSettings(.playback)
    check(router.menuPath == [.equalizer], "navigation: stale back cannot dismiss a nested detail")
    router.menuPath = []
    router.closeSettings(.playback)
    check(router.menuRoot == nil && router[path: .library] == [.playlist("test")],
          "navigation: menu settings return to the original tab history")
    for width: CGFloat in [288, 336, 420] {
        let drawer = DrawerPull()
        drawer.travel = width
        drawer.begin()
        drawer.move(by: width * 0.5)
        check(drawer.progress == 0.5, "navigation: drawer follows the finger at every width")
        drawer.live.value = 0.5
        drawer.begin()
        drawer.move(by: -width / 4)
        check(drawer.progress == 0.25, "navigation: drawer reverses at the visible fraction")
    }
}

private func testStudioTransfer() {
    let one = SongLine(artist: "Aria", title: "First")
    let two = SongLine(artist: "River", title: "Next")
    var pending = StudioTransferSelection(MusicTransfer(name: "Sample", lists: [
        .init(title: "", key: nil, names: [one]),
        .init(title: "Sunrise", key: "a", names: [one, two]),
        .init(title: "Moon", key: "b", names: [two])
    ], skipped: 2))
    check(pending.count == 4 && pending.all, "studio: transfer includes every row by default")
    pending.toggle(1)
    pending.toggle(-1)
    pending.toggle(3)
    check(!pending.all && pending.count == 2, "studio: unselected and out-of-range rows")
    let chosen = pending.source.selecting(pending.chosen)
    check(chosen.lists.map(\.title) == ["", "Moon"] && chosen.skipped == 2, "studio: preserve favorites, order and skipped count")
    pending.toggleAll()
    check(pending.count == 4 && pending.all, "studio: select all after filtering")
    pending.toggleAll()
    check(pending.count == 0 && pending.chosen.isEmpty, "studio: clear all disables import")
    pending.toggle(1)
    check(pending.count == 2 && pending.chosen == [1], "studio: reselect single list")
}

@MainActor
private func testSettingsPages() {
    let languages: [AppLanguage] = [.en, .de, .ru]
    let all = SettingsPage.allCases
    check(all == [.appearance, .language, .playback, .library, .sync, .news],
          "settings: both profile drawers expose the same six destinations")
    check(Set(all.map { $0.symbol }).count == 6, "settings: each page has a distinct icon")
    for language in languages {
        let labels = language.strings
        let names = Set(all.compactMap { labels[$0.title] })
        check(names.count == all.count, "studio: unique settings in \(language)")
        for item in all {
            let query = labels[item.title] ?? ""
            check(item.matches(query.uppercased(), language: language), "studio: local setting \(item)")
            check(!item.matches("___zzzznotasettingsname", language: language), "studio: absent setting")
        }
        check(SettingsPage.playback.matches(labels[.equalizer] ?? "", language: language),
              "studio: search includes playback features")
    }
    for page in all {
        let route = AppRoute.settings(page)
        let classic = AppRouter()
        classic.openMenuScreen(route)
        check(classic.menuRoot == route && classic.menuPath.isEmpty, "classic: direct drawer route \(page)")
        let studio = AppRouter()
        studio.isDrawerOpen = true
        studio.open(route)
        check(!studio.isDrawerOpen && studio[path: .home] == [route], "studio: direct drawer route \(page)")
    }
    check(StatsPeriod.week.studioLabel == .studioWeek && StatsPeriod.month.studioLabel == .studioMonth &&
          StatsPeriod.all.studioLabel == .statsAll, "studio: rolling periods")
}

@MainActor
private func testInterfaceChoice() {
    let suite = "sone.tests.interface.\(UUID().uuidString)"
    guard let defaults = UserDefaults(suiteName: suite) else { return check(false, "interface: no defaults") }
    defer { defaults.removePersistentDomain(forName: suite) }

    let key = "ui.shell.v1"
    check(InterfaceChoice(defaults: defaults).mode == .classic, "interface: absent means classic")
    check(defaults.object(forKey: key) == nil, "interface: reading the default does not write it")
    defaults.set("other", forKey: key)
    check(InterfaceChoice(defaults: defaults).mode == .classic, "interface: unknown value means classic")
    defaults.set(Data([0]), forKey: key)
    check(InterfaceChoice(defaults: defaults).mode == .classic, "interface: wrong type means classic")

    // An older version kept one switch for all wallpapers.
    defaults.set(true, forKey: "ui.studio.wallpaper")
    defaults.set("liquidZinc", forKey: "settings.wallpaper")
    check(!InterfaceChoice(defaults: defaults).showsStudioPhoto, "studio: a classic wallpaper no longer shows")
    defaults.set("photo", forKey: "settings.wallpaper")
    check(InterfaceChoice(defaults: defaults).showsStudioPhoto, "studio: the photo of an older version stays")
    InterfaceChoice(defaults: defaults).showsStudioPhoto = false
    check(!InterfaceChoice(defaults: defaults).showsStudioPhoto, "studio: the black canvas is remembered")

    let router = AppRouter()
    router[path: .library] = [.settings(.language)]
    router.select(.search)
    router.open(.playlist("test"))
    router.openMenuScreen(.settings(.appearance))
    let choice = InterfaceChoice(defaults: defaults)
    for design in ["liquidGlass", "aero", "neon", "scrapbook", "silk", "blockworld"] {
        defaults.set(design, forKey: "settings.design")
        defaults.set("photo", forKey: "settings.wallpaper")
        choice.select(.studio, router: router)
        check(router.menuRoot == nil && !router.isDrawerOpen && router.tab == .search &&
              router[path: .search] == [.playlist("test"), .settings(.appearance)],
              "interface: \(design) stays in appearance on the current tab")
        check(choice.mode == .studio && defaults.string(forKey: key) == "studio", "interface: \(design) enters Studio")
        check(InterfaceChoice(defaults: defaults).mode == .studio, "interface: \(design) relaunches into Studio")
        choice.select(.studio, router: router)
        check(router[path: .search].count == 2, "studio: applying twice does not duplicate settings")
        choice.select(.classic, router: router)
        check(defaults.string(forKey: key) == "classic" && InterfaceChoice(defaults: defaults).mode == .classic,
              "interface: \(design) relaunches into Sone")
        check(defaults.string(forKey: "settings.design") == design && defaults.string(forKey: "settings.wallpaper") == "photo",
              "interface: \(design) and wallpaper stay intact")
        check(router.tab == .search && router[path: .search] == [.playlist("test")] && router.menuRoot == .settings(.appearance),
              "interface: \(design) retains paths and settings")
        check(router[path: .library] == [.settings(.language)], "interface: a hidden tab keeps its history")
    }

    router.closeMenuScreen()
    router.openMenuScreen(.settings(.playback))
    router.open(.equalizer)
    choice.select(.studio, router: router)
    check(router[path: .search] == [.playlist("test"), .settings(.playback), .equalizer],
          "interface: Studio receives the entire settings branch")
    choice.select(.classic, router: router)
    check(router.menuRoot == .settings(.playback) && router.menuPath == [.equalizer] &&
          router[path: .search] == [.playlist("test")], "interface: classic restores the visible subpage")

    defaults.set("studio", forKey: key)
    let relaunched = InterfaceChoice(defaults: defaults)
    let fresh = AppRouter()
    relaunched.select(.studio, router: fresh)
    check(fresh.menuRoot == nil, "interface: tapping the selected option is a no-op")
    relaunched.select(.classic, router: fresh)
    check(fresh.menuRoot == nil && fresh.tab == .home && fresh.isAtFirstScreen,
          "interface: changing modes outside settings does not present them")
}

private func testHeadphoneRoutes() {
    var route = HeadphoneRoute()
    let selected = BluetoothDevice(id: "A", name: "Test")
    let other = BluetoothDevice(id: "B", name: "Test")
    check(!route.update(selected, selected: nil, active: true), "connect: opt-in required")
    check(!route.update(selected, selected: "A", active: true), "connect: selecting an active device never starts audio")
    check(!route.update(other, selected: "A", active: true), "connect: same name is not same route")
    check(route.update(selected, selected: "A", active: true), "connect: one matching route transition")
    check(!route.update(selected, selected: "A", active: true), "connect: duplicate notification")
    check(!route.update(nil, selected: "A", active: true), "connect: no speaker takeover")
    check(!route.update(selected, selected: "A", active: false), "connect: ignore background connections")
    check(!route.update(selected, selected: "A", active: true), "connect: no delayed autoplay on foreground")
}

// MARK: - Search history

private func testSearchHistory() {
    var history = SearchHistory()
    for number in 1...25 { history.add("query \(number)") }
    check(history.queries.count == 20 && history.queries.first == "query 25" && history.queries.last == "query 6",
          "history: the last 20 queries, newest first")
    history.add("  QUERY   10 ")
    check(history.queries.first == "QUERY 10" && history.queries.count == 20
        && history.queries.filter { $0.lowercased() == "query 10" }.count == 1, "history: a repeated query moves to the top")

    history = SearchHistory(["кино", "Ёлка", "Beyoncé"])
    check(history.queries == ["кино", "Ёлка", "Beyoncé"], "history: keeps its order")
    history.add("КИНО")
    history.add("елка")
    history.add("beyonce")
    check(history.queries == ["beyonce", "елка", "КИНО"], "history: neither case nor accents make a second entry")
    history.add(" \n ")
    history.add(String(repeating: "a", count: 201))
    check(history.queries.count == 3, "history: nothing empty and no whole texts")
    history.remove("Кино")
    history.remove("unknown")
    check(history.queries == ["beyonce", "елка"], "history: one entry goes, the others stay")

    let defaults = UserDefaults(suiteName: "sone.tests")!
    history.save(in: defaults)
    check(SearchHistory(from: defaults) == history, "history: survives a restart")
    defaults.set((0..<50).map { "q\($0 % 30)" }, forKey: "searchHistory")
    let read = SearchHistory(from: defaults).queries
    check(read.count == 20 && Set(read).count == 20 && read.first == "q0", "history: stored entries are checked again")
    history.clear()
    history.save(in: defaults)
    check(history.queries.isEmpty && SearchHistory(from: defaults).queries.isEmpty, "history: cleared for good")
}

// MARK: - Search inside of a list

private func testListSearch() {
    let songs = [
        (title: "Группа крови", artist: "Кино"), (title: "Ёлочка", artist: "Хор"), (title: "Halo", artist: "Beyoncé"),
        (title: "Мой рай", artist: "MACAN"), (title: "Around the World", artist: "Daft Punk")
    ]
    func found(_ text: String, _ order: ListOrder = .original) -> [String] {
        order.arrange(songs, matching: text) { $0 }.map(\.title)
    }
    check(found("КРОВ") == ["Группа крови"] && found("кино") == ["Группа крови"], "list: Cyrillic by title and artist, in any case")
    check(found("daft") == ["Around the World"] && found("WORLD") == ["Around the World"], "list: Latin by artist and title, in any case")
    check(found("елочка") == ["Ёлочка"] && found("мои") == ["Мой рай"] && found("beyonce") == ["Halo"], "list: letters with and without accents")
    check(found("кино крови") == ["Группа крови"] && found("punk around") == ["Around the World"], "list: words of both names in any order")
    check(found("macan рай") == ["Мой рай"], "list: both alphabets in one query")
    check(found("кино halo").isEmpty && found("nothing").isEmpty, "list: every word has to fit")
    check(found("").count == 5 && found(" ! ").count == 5, "list: without words everything stays")
    check(found("а", .artist) == ["Мой рай", "Группа крови", "Ёлочка"], "list: what was found is sorted")
}

// MARK: - Filters of the search

private func track(_ id: String, _ artist: String?) -> Track {
    Track(id: id, source: .online(OnlineReference(site: .youtube, id: id)), title: "Song", artist: artist, duration: 200, coverName: nil)
}

private func testSearchFilters() {
    let parts: [SearchFilter] = [.tracks, .artists, .albums, .playlists]
    check(parts.allSatisfy(SearchFilter.all.shows), "filter: everything shows all parts")
    check(parts.allSatisfy { filter in parts.filter(filter.shows) == [filter] }, "filter: every other one shows only its own part")
    let items = Array(1...9)
    check(SearchFilter.all.visible(items, of: .albums) == [1, 2, 3] && SearchFilter.albums.visible(items, of: .albums) == items
        && SearchFilter.albums.visible(items, of: .artists).isEmpty, "filter: a part is short between others and whole on its own")
    check(SearchFilter.allCases.filter(\.asksSites) == [.all, .tracks, .artists, .youtube, .soundcloud, .deezer],
          "filter: albums, playlists and library do not wait for the internet")
    check(SearchFilter.all.choices == [.all, .youtube, .soundcloud, .deezer, .library] &&
          SearchFilter.artists.choices.contains(.artists), "filter: sources first and entity drills stay accessible")
    check(SearchFilter.library.showsLibrary && !SearchFilter.library.showsOnline &&
          !SearchFilter.youtube.showsLibrary && SearchFilter.youtube.showsOnline, "filter: sources never mix with the local list")
    testSearchProviders()

    let index = SearchIndex(
        artists: [
            LibraryArtist(id: "кино-театр", name: "Кино-театр", trackIDs: ["2"]), LibraryArtist(id: "кино", name: "Кино", trackIDs: ["1", "3"]),
            LibraryArtist(id: "beyoncé", name: "Beyoncé", trackIDs: ["4"])
        ],
        albums: [
            LibraryAlbum(id: "a", title: "Группа крови", artist: "Кино", trackIDs: ["1"]),
            LibraryAlbum(id: "b", title: "Lemonade", artist: "Beyoncé", trackIDs: ["4"])
        ]
    )
    let tracks = [track("5", "Кино"), track("6", "Кинопробы"), track("7", "Beyoncé"), track("8", nil), track("9", "Someone"), track("10", "Someone")]
    let named = index.artists("кИНО", among: tracks, namesOnly: true)
    check(named.map(\.name) == ["Кино", "Кино-театр", "Кинопробы"], "filter: the exact artist first, nobody twice")
    check(named.first?.trackIDs == ["1", "3"] && named.last?.trackIDs.isEmpty == true && named.last?.track?.id == "6",
          "filter: artists of the library know their songs")
    let everyone = index.artists("кино", among: tracks, namesOnly: false)
    check(everyone.map(\.name) == ["Кино", "Кино-театр", "Кинопробы", "Beyoncé", "Someone"] && everyone[3].trackIDs == ["4"],
          "filter: then whoever sings the songs that were found")
    check(index.albums("beyonce").map(\.id) == ["b"] && index.albums("ГРУППА кино").map(\.id) == ["a"], "filter: albums by title and artist")
    let lists = ["Утро", "Morning Кофе", "Спорт"].map { LibraryPlaylist(id: $0, title: $0, entries: []) }
    check(SearchIndex.playlists("кофе morn", in: lists).map(\.id) == ["Morning Кофе"], "filter: playlists by title")
    check(index.artists("?", among: tracks, namesOnly: false).isEmpty && index.albums("").isEmpty
        && SearchIndex.playlists(" ", in: lists).isEmpty, "filter: nothing without words")
}

private func testSearchProviders() {
    func upload(_ id: String, _ title: String, _ artist: String = "Test") -> OnlineTrack {
        OnlineTrack(soundcloud: id, page: "", title: title, artist: artist, user: artist, duration: 200, cover: nil)
    }
    let rows = [upload("a", "Example (Acoustic)"), upload("b", "Example (Official Live Video Paris)"),
                upload("c", "Example (Live Berlin)"), upload("d", "Example (Official Video)", "Test Official"),
                upload("e", "Example"), upload("f", "Example", "Test Band")]
    let ranked = SongRanking.rank([rows], query: ["example"], known: [], matching: 0)
    check(ranked.map(\.id) == ["e", "f", "a", "b", "c"], "search: original first, venues and distinct artists preserved")
    let live = SongRanking.rank([rows], query: ["example", "live", "berlin"], known: [], matching: 0)
    check(live.first?.id == "c", "search: an explicit version wins")
    let known = SongRanking.searchPrint(artist: "Test", title: "Example", duration: 200)
    let rest = SongRanking.rank([rows], query: ["example"], known: [known], matching: 1)
    check(rest.map(\.id) == ["f", "a", "b", "c"], "search: only the known recording disappears")
    check(ExternalSearch.amazon.rawValue == "https://music.amazon.com/search/", "search: Amazon Music destination")
    let yt = OnlineTrack(youtube: "1", title: "Song", channel: "Test", duration: 200)
    let sc = OnlineTrack(soundcloud: "1", page: "", title: "Song", artist: "Test", user: "Test", duration: 200, cover: nil)
    let localYT = track("1", "Test")
    let localSC = Track(id: "2", source: .online(OnlineReference(site: .soundcloud, id: "1")),
                        title: "Song", artist: "Test", duration: 200, coverName: nil)
    let result = OnlineSearch.project(merged: [], lists: [[yt, yt], [sc], []],
                                      stored: [localSC, localYT], failed: [.deezer])
    check(result.all.isEmpty && result.tracks(on: .youtube) == [localYT] && result.tracks(on: .soundcloud) == [localSC],
          "search: two provider IDs survive cross-site and library deduplication")
    check(result.failures(on: .youtube).isEmpty && result.failures(on: .deezer) == [.deezer],
          "search: each provider reports only its own failures")
    check(ExternalSearch.term("И /A+B?&") == "%D0%98%20%2FA%2BB%3F%26" &&
          ExternalSearch.term("https://open.spotify.com/track/1") == nil && ExternalSearch.term(" ") == nil &&
          ExternalSearch.term(String(repeating: "x", count: 1025)) == nil, "search: encode words only in external navigation")
}

// MARK: - Swipes over a song

private func testRowSwipe() {
    let song = RowSwipeRule(stages: [.right, .farRight, .left])
    func begins(_ x: CGFloat, _ dx: CGFloat, _ dy: CGFloat, isCaught: Bool = false) -> Bool {
        song.begins(at: x, moving: CGPoint(x: dx, y: dy), isCaught: isCaught)
    }
    check(!begins(0, 40, 0) && !begins(27.9, 40, 0) && begins(28, 40, 0), "swipe: the left edge belongs to the way back")
    check(!begins(10, 40, 0, isCaught: true), "swipe: even when the row still moves")
    check(!begins(200, 10, 40) && !begins(200, 14, 10) && begins(200, 14.1, 10) && begins(200, -15, -10), "swipe: only clearly to the side")
    check(!begins(200, 0, 0) && begins(200, 0, 5, isCaught: true), "swipe: a row on its way back can be caught")
    let onlyLeft = RowSwipeRule(stages: [.left], destructive: [.left])
    check(!onlyLeft.begins(at: 200, moving: CGPoint(x: 40, y: 0)) && onlyLeft.begins(at: 200, moving: CGPoint(x: -40, y: 0)),
          "swipe: nothing begins on a side without an action")

    check(song.pull(for: 12) == 0 && song.pull(for: -12) == 0 && song.pull(for: 13) == 1 && song.pull(for: -40) == -28,
          "swipe: the row rests for 12 points and does not jump then")
    check(song.pull(for: 5, isCaught: true) == 5 && onlyLeft.pull(for: 90) == 0, "swipe: a caught row follows at once")
    check(song.pull(for: 262) == 210 && song.pull(for: -262) == -210, "swipe: far out the row resists")

    check(song.armed(at: 69) == nil && song.armed(at: 70) == .right && song.armed(at: 169) == .right && song.armed(at: 170) == .farRight
        && song.armed(at: -69) == nil && song.armed(at: -70) == .left, "swipe: thresholds")
    check(RowSwipeRule(stages: [.right]).armed(at: 190) == .right, "swipe: without a far action the near one stays")
    check(song.chosen(at: 80, velocity: 0) == .right && song.chosen(at: 40, velocity: 0) == nil, "swipe: a slow pull needs its whole way")
    check(song.chosen(at: 30, velocity: 400) == .right && song.chosen(at: 20, velocity: 4000) == nil, "swipe: a flick is enough, a twitch is not")
    check(song.chosen(at: 100, velocity: -900) == nil, "swipe: a movement back calls it off")
    check(onlyLeft.chosen(at: -40, velocity: -2000) == nil && onlyLeft.chosen(at: -70, velocity: -10) == .left,
          "swipe: removing needs a real pull")
}

// MARK: - Choosing several songs

private func testSongChoice() {
    let all = ["a", "b", "c", "d"]
    check(SongChoice.toggledAll([], shown: all) == Set(all) && SongChoice.isAll(Set(all), shown: all),
          "choice: all of an unfiltered list")
    check(SongChoice.toggledAll(Set(all), shown: all).isEmpty, "choice: a second tap lets all go")
    check(SongChoice.toggledAll(["a"], shown: all) == Set(all), "choice: a part becomes all")

    let found = ["b", "c"]
    check(SongChoice.toggledAll([], shown: found) == ["b", "c"], "choice: under a search only what was found")
    check(SongChoice.toggledAll(["a"], shown: found) == ["a", "b", "c"], "choice: hidden songs stay chosen")
    check(SongChoice.toggledAll(["a", "b", "c"], shown: found) == ["a"], "choice: hidden songs are not let go")
    check(!SongChoice.isAll(["a", "d"], shown: found), "choice: as many chosen as found is not all")
    check(SongChoice.hidden(["a", "b", "d"], shown: found) == 2 && SongChoice.hidden(["b"], shown: found) == 0,
          "choice: counts what the search hides")

    check(!SongChoice.isAll([], shown: []) && !SongChoice.isAll(["a"], shown: []), "choice: nothing found is never all")
    check(SongChoice.toggledAll(["a"], shown: []) == ["a"], "choice: nothing found changes nothing")

    let twice = ["a", "b", "a"]
    check(SongChoice.isAll(["a", "b"], shown: twice) && SongChoice.toggledAll(["a", "b"], shown: twice).isEmpty,
          "choice: a song that is in the list twice counts once")

    let many = (0..<20_000).map(String.init)
    check(SongChoice.isAll(SongChoice.toggledAll([], shown: many), shown: many), "choice: long list")
}

/// The screens sort only the chosen songs. That must give the order of the whole sorted list.
private func testChosenOrder() {
    let names = ["1": "Delta", "2": "alpha", "3": "Charlie", "4": "alpha", "5": "Bravo"]
    let ids = ["1", "2", "3", "4", "5"]
    let chosen: Set<String> = ["1", "2", "4", "5"]
    let same = ListOrder.allCases.allSatisfy { order in
        func arrange(_ list: [String]) -> [String] {
            order.arrange(list, matching: "") { (title: names[$0] ?? "", artist: "") }
        }
        return arrange(ids.filter(chosen.contains)) == arrange(ids).filter(chosen.contains)
    }
    check(same, "choice: the same order as on the screen")
}
