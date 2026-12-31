// Runs on Windows with `powershell -File scripts/typecheck.ps1 -Tests`: the real code of the app, linked with the stubs of
// the Apple frameworks. No pictures, no sound, no interface. Lies outside of Sone/, so it is never part of the app.
import Foundation

private var failures = 0

func check(_ isTrue: Bool, _ name: String) {
    if !isTrue { failures += 1 }
    print(isTrue ? "ok   " : "FAIL ", name)
}

// MARK: - Collage of the mixes by genre

func song(_ number: Int, cover: String?, file: String? = nil) -> Track {
    Track(id: "\(number)", source: .online(OnlineReference(site: .deezer, id: "\(number)")), title: "Song \(number)",
          artist: "Artist \(number)", duration: 200, coverName: file, coverURL: cover)
}

private func cover(_ number: Int) -> String { "https://cdn-images.dzcdn.net/images/cover/\(number)/1000x1000-000000-80-0-0.jpg" }

/// What `ArtCover` relies on: four different covers, or at most one song.
private func isSound(_ art: CoverArt) -> Bool {
    guard let covers = art.collage else { return art.tracks.count <= 1 }
    return covers.count == 4 && Set(covers.map { $0.coverName ?? $0.coverURL ?? "" }).count == 4
        && covers.allSatisfy { $0.coverName?.isEmpty == false || $0.coverURL.map(RemoteCovers.isAllowed) == true }
}

private func testCollages() {
    let broken: [String?] = [nil, "", " ", "https://", "http://cdn-images.dzcdn.net/a.jpg", "https://example.com/a.jpg", "::%%"]
    check(MixKind.genres.count == 6, "six mixes by genre")
    check(Set(MixKind.allCases.map(\.id)).count == MixKind.allCases.count, "every mix has an id of its own")
    for kind in MixKind.genres {
        var isGood = true
        for count in 0...GenreMixes.length {
            let distinct = Mix(kind: kind, tracks: (0..<count).map { song($0, cover: cover($0)) })
            let same = Mix(kind: kind, tracks: (0..<count).map { song($0, cover: cover(0)) })
            let mixed = Mix(kind: kind, tracks: (0..<count).map { song($0, cover: $0 % 3 == 0 ? cover($0) : broken[$0 % broken.count]) })
            let bad = Mix(kind: kind, tracks: (0..<count).map { song($0, cover: broken[$0 % broken.count]) })
            let arts = [distinct, same, mixed, bad].map { CoverArt(collageOf: $0.tracks) }
            isGood = isGood && arts.allSatisfy(isSound)
                && (arts[0].collage != nil) == (count >= 4)
                && arts[0].collage?.map(\.id) ?? ["0", "1", "2", "3"] == ["0", "1", "2", "3"]
                && arts[1].collage == nil && arts[3].collage == nil
                && arts.allSatisfy { $0.tracks.isEmpty == (count == 0) }
        }
        check(isGood, "\(kind.rawValue): collage of 0...\(GenreMixes.length) songs with good, equal, broken and empty covers")
    }
    check(CoverArt(collageOf: [song(0, cover: nil), song(1, cover: "::%%"), song(2, cover: cover(2))]).tracks.map(\.id) == ["2"],
          "one good cover stands alone instead of the drawn one")
    check(CoverArt(collageOf: (0..<5).map { song($0, cover: nil, file: "\($0).jpg") }).collage?.count == 4, "covers of files")
    check((0...6).allSatisfy { count in
        (CoverArt(tracks: (0..<count).map { song($0, cover: nil) }).collage?.count ?? 4) == 4
    }, "a collage never has fewer than four quarters")
    check(broken.compactMap { $0 }.allSatisfy { address in
        !RemoteCovers.isAllowed(address)
            && CoverImageCache.Size.allCases.allSatisfy { !CoverAddress.candidates(address, for: $0).isEmpty }
    }, "broken addresses are refused")
}

// MARK: - Liked songs of Exportify

private let csv = """
Track URI,Track Name,Album Name,Artist Name(s),Duration (ms)
spotify:track:0000000000000000000001,One,Album,Artist,200000
"""

private func zip(_ names: [String]) -> Data { zip(names.map { ($0, csv) }) }

/// An archive whose files are only stored, not packed.
private func zip(_ entries: [(name: String, csv: String)]) -> Data {
    func bytes(_ value: Int, _ count: Int) -> [UInt8] { (0..<count).map { UInt8(value >> ($0 * 8) & 0xFF) } }
    var files: [UInt8] = []
    var table: [UInt8] = []
    for (name, text) in entries {
        let content = [UInt8](text.utf8)
        let checksum = Int(~content.reduce(~UInt32(0)) { crc, byte in
            (0..<8).reduce(crc ^ UInt32(byte)) { value, _ in value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1 }
        })
        let path = [UInt8](name.utf8)
        let common = bytes(0x800, 2) + bytes(0, 2) + bytes(0, 4) + bytes(checksum, 4) + bytes(content.count, 4)
            + bytes(content.count, 4) + bytes(path.count, 2) + bytes(0, 2)
        table += bytes(0x0201_4B50, 4) + bytes(20, 2) + bytes(20, 2) + common + bytes(0, 10) + bytes(files.count, 4) + path
        files += bytes(0x0403_4B50, 4) + bytes(20, 2) + common + path + content
    }
    return Data(files + table + bytes(0x0605_4B50, 4) + bytes(0, 4) + bytes(entries.count, 2) + bytes(entries.count, 2)
        + bytes(table.count, 4) + bytes(files.count, 4) + bytes(0, 2))
}

private func testLikedSongs() throws {
    let liked = [
        "liked_songs.csv", "Liked_Songs.csv", "Liked Songs.csv", "LIKED-SONGS.CSV", "  Liked__Songs .csv", "Lieblingssongs.csv",
        "export/Lieblingssongs.csv", "a/b/LIEBLINGSSONGS.csv", "export\\Lieblingssongs.csv", "Любимые_треки.csv", "любимые-треки.csv",
        "export/Любимые.csv", "Saved_Tracks.csv", "favorites.csv", "Favoriten.csv", "My_Music.csv", "Liked_Songs (1).csv", "Lieblingssongs"
    ]
    for name in liked { check(LikedSongs.isName(name), "liked: \(name)") }
    let others = [
        "", ".csv", "liked.csv", "Liked_Songs_2020.csv", "My_Liked_Songs.csv", "Lieblingssongs/Rock.csv", "Любимые_песни_лета.csv",
        "Favorites 2.csv", "(1).csv"
    ]
    for name in others { check(!LikedSongs.isName(name), "playlist: \(name)") }

    // The way of a whole archive. The names in it stay apart from their folders.
    for name in ["liked_songs.csv", "Lieblingssongs.csv", "export/Lieblingssongs.csv", "Любимые_треки.csv"] {
        let profile = try PlaylistImporter.profile(zip: zip([name, "export/Road_Trip.csv"]), name: "spotify")
        check(profile.liked.map(\.title) == ["One"] && profile.playlists.map(\.title) == ["Road Trip"], "ZIP with \(name)")
    }
    let plain = try PlaylistImporter.profile(zip: zip(["Lieblingssongs/Rock.csv"]), name: "spotify")
    check(plain.liked.isEmpty && plain.playlists.map(\.title) == ["Rock"], "ZIP: a folder says nothing about its files")
}

// MARK: - Files as Exportify writes them today

private let bom = "\u{FEFF}"
private let header = "Track URI,Track Name,Album Name,Artist Name(s),Release Date,Duration (ms),Popularity,Explicit,Added By,Added At,"
    + "Genres,Record Label,Danceability,Energy,Key,Loudness,Mode,Speechiness,Acousticness,Instrumentalness,Liveness,Valence,Tempo,Time Signature"
private let duet = "spotify:track:0000000000000000000002,\"Песня, часть 2\",Альбом,\"ФОГЕЛЬ;Вектор А\",2024-01-01,185000,10,false,,2024-01-01T00:00:00Z"
private let solo = "\"spotify:track:0000000000000000000003\",\"Соло\",\"Альбом\",\"ФОГЕЛЬ\",2024-01-01,200000"

private func failure(_ work: () throws -> Void) -> PlaylistImportFailure? {
    do { try work() } catch { return error as? PlaylistImportFailure }
    return nil
}

private func testExportify() throws {
    // The mark sits right in front of the first column, which is the one with the number of the song.
    for (name, text) in [
        ("BOM", bom + header + "\r\n" + duet + "\r\n"), ("BOM before quotes", bom + "\"Track URI\",\"Track Name\",\"Artist Name(s)\"\n"
            + "spotify:track:0000000000000000000002,Имя,ФОГЕЛЬ\n"),
        ("two BOMs", bom + bom + header + "\n" + duet), ("no BOM", header + "\n" + duet)
    ] {
        let tracks = try? ExportifyCSV.tracks(Data(text.utf8))
        check(tracks?.map(\.id) == ["0000000000000000000002"], "CSV with \(name)")
    }

    let song = try ExportifyCSV.tracks(Data((bom + header + "\n" + duet).utf8))[0]
    check(song.title == "Песня, часть 2" && song.duration == 185, "title with a comma and the duration")
    check(song.artist == "ФОГЕЛЬ, Вектор А", "several artists are shown with a comma")
    for (field, expected) in [("1e25", 0.0), ("1e308:00", 0.0), ("3:05.5", 185.5)] {
        let row = duet.replacingOccurrences(of: "185000", with: field)
        let parsed = try ExportifyCSV.tracks(Data((header + "\n" + row).utf8))
        check(parsed.count == 1 && parsed.first?.duration == expected, "CSV: retain song for duration \(field)")
    }

    // Real files without songs have 255 to 258 bytes: the header, sometimes with a mark and a line break.
    for text in [bom + header, bom + header + "\r\n", header + "\n", header + "\r\n\r\n", bom, ""] {
        for name in ["Liked_Songs", "Saved_Albums", "DJ"] {
            check(failure { _ = try PlaylistImporter.playlist(csv: Data(text.utf8), name: name) } == .noSongs,
                  "\(name).csv with \(text.utf8.count) bytes has no songs")
        }
    }
    check(failure { _ = try PlaylistImporter.playlist(csv: Data("a,b\n1,2".utf8), name: "x") } == .file, "another CSV is no Exportify")

    let empty = bom + header + "\r\n"
    let full = bom + header + "\r\n" + duet + "\r\n" + solo + "\r\n"
    let profile = try PlaylistImporter.profile(zip: zip([
        ("Liked_Songs.csv", empty), ("123авб.csv", full), ("DJ.csv", empty), ("Бебебе.csv", full), ("Saved_Albums.csv", empty)
    ]), name: "spotify")
    check(profile.playlists.map(\.title) == ["123авб", "Бебебе"], "ZIP: no playlists for empty files")
    check(profile.playlists.allSatisfy { $0.tracks.count == 2 } && profile.liked.isEmpty, "ZIP: all songs of the others")
    check(profile.skipped == 3, "ZIP: empty files are counted")
    check(failure { _ = try PlaylistImporter.profile(zip: zip([("DJ.csv", empty), ("Liked_Songs.csv", empty)]), name: "x") } == .noSongs,
          "ZIP with nothing but empty files")
}

// MARK: - Search and long lists

private func testQueries() {
    for artist in ["ФОГЕЛЬ;Вектор А", "ФОГЕЛЬ; Вектор А", "ФОГЕЛЬ, Вектор А"] {
        check(SongText.query(artist, "Песня; часть 2") == "ФОГЕЛЬ Вектор А Песня; часть 2", "query for \(artist)")
    }
    let lines = VKAndTextImporter.songs(in: "ФОГЕЛЬ;Вектор А - Песня\n1. Кино — Группа крови (4:45)\nno dash")
    check(lines == [SongLine(artist: "ФОГЕЛЬ, Вектор А", title: "Песня"), SongLine(artist: "Кино", title: "Группа крови", duration: 285)],
          "text list with several artists")
}

private func line(_ number: Int) -> SongLine { SongLine(artist: "Artist", title: "\(number)") }

private func answer(_ line: SongLine) -> OnlineTrack {
    OnlineTrack(site: .deezer, id: line.title, page: "", title: line.title, artist: line.artist, album: "", duration: 0, cover: nil)
}

/// How many questions run at the same time, and how often each song was asked for.
private actor Traffic {
    private(set) var peak = 0
    private(set) var asked: [String: Int] = [:]
    private var running = 0

    func begin(_ title: String) -> Int {
        running += 1
        peak = max(peak, running)
        asked[title, default: 0] += 1
        return asked[title] ?? 0
    }

    func end() { running -= 1 }
}

@MainActor
private final class Log {
    var portions: [[String]] = []
    var steps: [ImportProgress] = []
    var saved: [String] { portions.flatMap { $0 } }
}

private func testTransfer() throws {
    check(PlaylistLink.isSpotifyProfile("https://open.spotify.com/intl-de/user/example?si=1"), "profile menu")
    check(PlaylistLink.isSpotifyProfile("spotify:user:example"), "profile URI")
    check(!PlaylistLink.isSpotifyProfile("https://example.com/user/example"), "unknown profile host")
    check(!PlaylistLink.isSpotifyProfile("https://open.spotify.com/playlist/example"), "playlist stays a link")
    check(OnlineSearch.sites == [.youtube, .soundcloud, .deezer], "three catalog sources")
    let tracks: [String: Any] = [
        "1": ["Track ID": 1, "Name": "A", "Artist": "One", "Loved": true, "Total Time": 91000],
        "2": ["Track ID": 2, "Name": "B", "Artist": "Two"],
        "3": ["Track ID": 3, "Name": "C", "Artist": "Two", "Podcast": true]
    ]
    let list: [String: Any] = ["Name": "Road", "Playlist Persistent ID": "ABC",
                               "Playlist Items": [2, 1, 2, 3, 5].map { ["Track ID": $0] }]
    let data = try PropertyListSerialization.data(fromPropertyList: ["Tracks": tracks, "Playlists": [list]], format: .xml, options: 0)
    let input = try MusicTransfer.apple(data)
    check(input.lists.map(\.count) == [1, 2], "favorites and ordered playlist")
    check(input.selecting([0]).lists.first?.names.first?.duration == 91, "Apple duration")
    check(input.selecting([1]).lists.first?.names.map(\.title) == ["B", "A"], "deduplication and order")
    check(input.selecting([]).lists.isEmpty, "no selection")
    check((try? MusicTransfer.apple(Data())) == nil, "invalid XML")
    let track = OnlineTrack(youtube: "test", title: "Test", channel: "Test", duration: 0)
    let profile = ImportedProfile(name: "Test", liked: [track], playlists: [ImportedPlaylist(key: "csv:a", title: "A", tracks: [track])])
    let selected = MusicTransfer.spotify(profile).selecting([1])
    check(selected.lists.count == 1 && selected.lists.first?.key == "csv:a", "skip liked tracks")
}

@MainActor
private func testBulkImport() async throws {
    let fast = BulkImport.Pace(parallel: 4, pause: .zero, cooldown: .zero)

    // 2000 songs, every tenth of them unknown.
    let log = Log()
    let traffic = Traffic()
    let stop = try await BulkImport.run((0..<2000).map(line), pace: fast) { line in
        _ = await traffic.begin(line.title)
        await Task.yield()
        await traffic.end()
        guard Int(line.title)! % 10 != 9 else { throw OnlineFailure.noMatch }
        return answer(line)
    } progress: { log.steps.append($0) } save: { log.portions.append($0.map(\.title)) }
    check(stop == nil && log.saved == (0..<2000).filter { $0 % 10 != 9 }.map(String.init), "2000 songs in the order of the list")
    check(log.portions.count == 100 && log.portions.allSatisfy { $0.count == 18 }, "saved in portions of 20 lines")
    let peak = await traffic.peak
    check(peak <= 4, "at most 4 questions at the same time, was \(peak)")
    check(log.steps.last == ImportProgress(done: 2000, total: 2000, found: 1800)
        && zip(log.steps, log.steps.dropFirst()).allSatisfy { $0.done <= $1.done && $0.found <= $1.found }, "progress only grows")

    // "Cancel" in the third portion.
    let cancelled = Log()
    var task: Task<ImportStop?, Error>?
    task = Task {
        try await BulkImport.run((0..<200).map(line), pace: fast) { line in
            try Task.checkCancellation()
            return answer(line)
        } progress: { if $0.done == 45 { task?.cancel() } } save: { songs in
            try Task.checkCancellation()
            cancelled.portions.append(songs.map(\.title))
        }
    }
    let reason = try await task?.value
    check(reason == .cancelled, "cancel ends the import")
    check(cancelled.saved.count >= 45 && cancelled.saved.count <= 60 && Set(cancelled.saved).count == cancelled.saved.count,
          "cancel keeps the songs found so far, also of the open portion")

    // The connection breaks after 50 songs.
    let offline = Log()
    let lost = try await BulkImport.run((0..<200).map(line), pace: fast) { line in
        guard Int(line.title)! < 50 else { throw URLError(.notConnectedToInternet) }
        return answer(line)
    } progress: { offline.steps.append($0) } save: { offline.portions.append($0.map(\.title)) }
    check(lost == .offline && offline.saved == (0..<50).map(String.init), "a lost connection keeps what was found")
    check(offline.steps.last?.done == 80, "a lost connection does not go through the whole list")

    // A server refuses a song once, another one always.
    let refused = Log()
    let questions = Traffic()
    let end = try await BulkImport.run((0..<30).map(line), pace: fast) { line in
        let count = await questions.begin(line.title)
        await questions.end()
        if line.title == "3" && count == 1 || line.title == "4" { throw OnlineFailure.rateLimited }
        return answer(line)
    } progress: { refused.steps.append($0) } save: { refused.portions.append($0.map(\.title)) }
    check(end == nil && refused.saved == (0..<30).filter { $0 != 4 }.map(String.init), "a refused song gets its place in the second round")
    let asked = await questions.asked
    check(asked["4"] == 2 && asked["5"] == 1, "only refused songs are asked for again")

    for (error, name) in [(URLError(.notConnectedToInternet) as Error, "offline"), (OnlineFailure.rateLimited, "limit")] {
        var isThrown = false
        do {
            _ = try await BulkImport.run((0..<40).map(line), pace: fast) { _ in throw error } progress: { _ in } save: { _ in }
        } catch { isThrown = true }
        check(isThrown, "nothing found: the reason is an error (\(name))")
    }
    var hasFailed = false
    do {
        _ = try await BulkImport.run((0..<40).map(line), pace: fast) { answer($0) } progress: { _ in } save: { _ in throw LibraryFailure.invalid }
    } catch { hasFailed = error is LibraryFailure }
    check(hasFailed, "an error of the library is not swallowed")
}

@MainActor
private func testScreenAwake() {
    var isAwake = false
    let screen = ScreenAwake { isAwake = $0 }
    screen.set(true, for: "car")
    screen.set(true, for: "import")
    screen.set(false, for: "import")
    check(isAwake, "the end of an import leaves the display on for the driving mode")
    screen.set(true, for: "import")
    screen.set(false, for: "car")
    check(isAwake, "the end of the driving mode leaves the display on for the import")
    screen.set(false, for: "import")
    screen.set(false, for: "import")
    check(!isAwake, "the display may switch off after both")
}

// MARK: - Start screen

@MainActor
private func testStart() {
    let station = RadioStation(id: "s", name: "S", stream: URL(string: "https://example.org/s")!, logo: nil, country: "", codec: "MP3", bitrate: 128, tags: [])
    let pins = [StartPin(.station(station)), StartPin(.playlist("gone")), StartPin(.favorites), StartPin(.playlist("c"))]
    let tiles = StartPinStore.tiles(pins: pins, played: ["b", "c", "gone"], all: ["a", "b", "c", "d", "e", "f"])
    check(tiles.map(\.id) == ["station\ns", "favorites", "playlist\nc", "playlist\nb", "playlist\na", "playlist\nd"],
          "pins first in their order, then the most played, no playlist twice and none that is gone")
    check(tiles.map(\.isPinned) == [true, true, true, false, false, false], "only pins wear the badge")
    let saved = try? JSONDecoder().decode([StartPin].self, from: JSONEncoder().encode(pins))
    check(saved == pins, "pins survive the settings")

    let art = CoverArt(collageOf: (0..<8).map { song($0, cover: cover($0)) })
    let failed = Set(art.shown(without: []).prefix(1).compactMap(\.coverURL))
    let shown = art.shown(without: failed)
    check(shown.count == 4 && shown.allSatisfy { !failed.contains($0.coverURL ?? "") }, "a spare cover replaces a broken one")
}

// MARK: - Playback after a restart

private func testPlaybackMemory() throws {
    var queue = PlaybackQueue()
    let songs = (0..<6).map { number in
        var track = song(number, cover: nil)
        track.playlistID = "p"
        return track
    }
    queue.start(songs, at: 2)
    queue.setShuffle(.normal)
    queue.repeatMode = .all
    queue.select("4")
    let memory = try JSONDecoder().decode(PlaybackMemory.Queue.self, from: JSONEncoder().encode(queue.memory))
    let library = Dictionary(uniqueKeysWithValues: (0..<6).map { ("\($0)", song($0, cover: nil)) })
    let restored = PlaybackQueue(memory, tracks: library)
    check(restored?.memory == queue.memory, "the queue comes back with its order, place, shuffle and repeat")
    check(restored?.current?.id == "4" && restored?.current?.playlistID == "p", "the same track is on, from the same playlist")

    var smaller = library
    smaller["4"] = nil
    let next = queue.positions[(queue.index + 1)...].first ?? queue.positions[0]
    let left = PlaybackQueue(memory, tracks: smaller)
    check(left?.list.count == 5 && left?.current?.id == "\(next)", "a deleted track makes room for the next one")
    check(left?.positions.sorted() == [0, 1, 2, 3, 4], "the order has no gaps after that")
    check(PlaybackQueue(memory, tracks: [:]) == nil, "nothing is left of an empty library")

    var damaged = memory
    damaged.order = [0, 0, 9]
    damaged.index = 77
    check(PlaybackQueue(damaged, tracks: library)?.positions == Array(0..<6), "a damaged order does not lose a track")

    let defaults = UserDefaults(suiteName: "sone.tests")!
    let place = PlaybackMemory.Place(trackID: "4", position: 83.25, station: nil)
    PlaybackMemory.save(place, in: defaults)
    check(PlaybackMemory.place(in: defaults) == place, "the second is kept exactly")
    PlaybackMemory.save(nil, in: defaults)
    check(PlaybackMemory.place(in: defaults) == nil, "nothing is on, nothing is kept")
}

// MARK: - Statistics

private func testStats() {
    func day(_ date: String, _ minutes: Double) -> ListeningStats.Day { .init(date: date, seconds: minutes * 60, plays: 2) }
    let days = (1...31).map { day(String(format: "2026-01-%02d", $0), 1) } + (1...9).map { day(String(format: "2026-02-%02d", $0), 0.5) }
    let weeks = ListeningStats.buckets(days, by: .week)
    check(weeks.count == 6 && weeks.last?.last == "2026-02-09" && weeks.last?.first == "2026-02-03", "weeks end today")
    check(weeks.first?.first == "2026-01-01" && weeks.reduce(0) { $0 + $1.plays } == 80, "weeks lose no day")
    let months = ListeningStats.buckets(days, by: .month)
    check(months.map(\.minutes) == [31, 5] && months.map(\.first) == ["2026-01-01", "2026-02-01"], "months follow the calendar")
    check(ListeningStats.buckets(days, by: .day).count == 40 && ListeningStats.buckets([], by: .month).isEmpty, "days and no days")

    check(ListeningStats.streak([10, 9, 8, 5, 4, 3, 2], today: 10) == .init(current: 3, longest: 4), "streak with today")
    check(ListeningStats.streak([9, 8], today: 10) == .init(current: 2, longest: 2), "today may still be silent")
    check(ListeningStats.streak([8, 7], today: 10) == .init(current: 0, longest: 2), "a silent day ends the streak")
    check(ListeningStats.streak([], today: 10) == .init(), "no history, no streak")

    let values = [0, 0, 1, 0.9, 0.1, 0, 0.4]
    let slopes = ActivityCurve.slopes(values)
    var isInside = true
    for index in 1..<values.count {
        let (from, to) = (values[index - 1], values[index])
        let points = [from, from + slopes[index - 1] / 3, to - slopes[index] / 3, to]
        for step in 0...20 {
            let (t, u) = (Double(step) / 20, 1 - Double(step) / 20)
            let value = u * u * u * points[0] + 3 * u * u * t * points[1] + 3 * u * t * t * points[2] + t * t * t * points[3]
            if value < min(from, to) - 1e-9 || value > max(from, to) + 1e-9 { isInside = false }
        }
    }
    check(isInside, "the curve stays between its values")
    check([0, 7, 45, 61, 500, 700, 5000, 100_000].allSatisfy { ChartScale.top(for: $0) >= max(1, $0) }, "every value fits below the upper line")
}

@main
enum Tests {
    static func main() async throws {
        // After a crash the last line has to be there.
        setvbuf(stdout, nil, _IONBF, 0)
        testPlayerPhases()
        testWallMotion()
        testCollages()
        try testLikedSongs()
        try testExportify()
        testQueries()
        try testTransfer()
        try await testBulkImport()
        try await testImportQueue()
        try await testImportScale()
        await testScreenAwake()
        await testStart()
        try testPlaybackMemory()
        testStats()
        try await testCore()
        testInterface()
        await testPerformance()
        try await testSync()
        try await testRecommendations()
        print(failures == 0 ? "all tests passed" : "\(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }
}
