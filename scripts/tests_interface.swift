// What the search, the lists and the swipes decide, without their views. Built and started together with tests.swift.
import Foundation

func testInterface() {
    testSongChoice()
    testChosenOrder()
    testHeadphoneRoutes()
    testSearchHistory()
    testListSearch()
    testSearchFilters()
    testRowSwipe()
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
    check(SearchFilter.allCases.filter(\.asksSites) == [.all, .tracks, .artists], "filter: albums and playlists do not wait for the internet")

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
