import Foundation

@MainActor
func testStudioDetails() {
    let tools = StudioSheet.tools(live: false)
    let music = StudioSheet.options(live: false)
    check(tools == [.equalizer, .speed, .timer] && music == [.queue, .lyrics] + tools,
          "Studio: each music shortcut also has a named action in the scrollable player menu")
    check(music.map { $0.label.title } == [.queue, .lyrics, .equalizer, .speed, .sleepTimer],
          "Studio: menu and shortcuts use the same accessible labels")
    check(StudioSheet.tools(live: true) == [.timer] && StudioSheet.options(live: true) == [.timer],
          "Studio: live radio keeps the timer without unsupported track effects")
    for (width, height) in [(320, 568), (568, 320), (667, 375), (740, 390), (850, 430)] {
        let frame = StudioLayout(width: CGFloat(width), height: CGFloat(height), top: 0, bottom: 21)
        let controls = frame.landscape ? CGFloat(width) - Studio.margin - 12 - frame.cover : CGFloat(width)
        check(frame.landscape == (width > height) && controls >= StudioLayout.controlsWidth,
              "Studio: six full-size controls fit at \(width) × \(height)")
        check(frame.focusedSide > 0 && frame.focusedSide <= frame.cover &&
              frame.focusedSide * 1.1 < frame.coverViewport &&
              (!frame.landscape || frame.coverViewport == frame.cover),
              "Studio: both adjacent previews fit without entering the control column at \(width) × \(height)")
    }
    let narrow = StudioLayout(width: 414, height: 375, top: 0, bottom: 0)
    check(!narrow.landscape && narrow.cover > 0, "Studio: a narrow window stacks the player before controls can clip")

    var pull = StudioCollectionPull()
    pull.update(-64)
    check(!pull.finish(), "Studio: a geometry change alone cannot show the filter")
    pull.begin()
    pull.update(-47)
    check(!pull.finish(), "Studio: a short pull never opens the filter")
    pull.begin()
    pull.update(-64)
    pull.update(-22)
    check(!pull.finish(), "Studio: reversing a pull cancels search")
    pull.begin()
    pull.update(-48)
    check(pull.finish() && !pull.finish(), "Studio: a pull reveals a single field")
    check(StudioCollectionPull.collapse(-12, height: 250) == 0 &&
          StudioCollectionPull.collapse(125, height: 250) == 0.5 &&
          StudioCollectionPull.collapse(500, height: 250) == 1, "Studio: cover follows bounded scroll distance")

    let motion = StudioCollectionMotion()
    motion.header(108)
    motion.action(109)
    check(!motion.compact, "Studio: a resting play control stays in the list")
    motion.action(107)
    check(motion.compact, "Studio: hand off play at the first pixel of overlap")
    motion.action(108)
    check(!motion.compact, "Studio: reverse handoff uses the same measured edge")
    motion.offset(125)
    check(motion.progress.value == 0.5 && !motion.compact, "Studio: cover motion does not move the play slot")
    motion.action(132)
    check(!motion.compact && motion.progress.value == 0.5,
          "Studio: moving the controls does not interrupt the cover transform")
    motion.offset(1200)
    check(motion.progress.value == 1, "Studio: scroll motion saturates when art leaves the viewport")

    let colors = StudioTints()
    let original = StudioTints.Key.artwork(custom: "a", cover: "cover")
    colors.keep(.graphite, for: original)
    check(colors.lookup(original) == .graphite &&
          colors.lookup(.artwork(custom: "b", cover: "cover")) == nil &&
          colors.lookup(.artwork(custom: "a", cover: "replacement")) == nil,
          "Studio: artwork revisions are independent in the palette cache")
    colors.keep(.graphite, for: original)
    for i in 1..<StudioTints.limit { colors.keep(.graphite, for: .station(String(i))) }
    check(colors.lookup(original) != nil, "Studio: replacing a sample does not consume an extra slot")
    colors.keep(.graphite, for: .station("new"))
    check(colors.lookup(original) == nil && colors.lookup(.station("new")) == .graphite,
          "Studio: palette slots evict the oldest entry")
    check(StudioTints().lookup(.station("new")) == nil, "Studio: session caches do not cross interface changes")

    let first = Track(id: "one", source: .file(URL(fileURLWithPath: "/one")), title: "Январь",
                      artist: "North", duration: 70, coverName: nil)
    let second = Track(id: "two", source: .file(URL(fileURLWithPath: "/two")), title: "Sommer",
                       artist: "Süd", duration: 55, coverName: nil)
    let anonymous = Track(id: "no-artist", source: first.source, title: "Solo", artist: nil, duration: 60, coverName: nil)
    let portrait = "https://cdn-images.dzcdn.net/images/artist/portrait/250.jpg"
    let album = "https://cdn-images.dzcdn.net/images/cover/album/250.jpg"
    let song = Track.picture(album, seed: "Song")
    var page = ArtistPage(library: [song, song], savedPortrait: portrait, loadingPopular: false, complete: true)
    check(ArtistPortrait.clearHeight(in: 844) == CGFloat(844) / 3 &&
          ArtistPortrait.clearHeight(in: 600) == 200 && ArtistPortrait.clearHeight(in: 300) == 128,
          "Artist: one third of the viewport stays clear above the independent caption")
    let gallery = ArtistPortrait(name: "North", page: page, height: 288, studio: true)
    check(gallery.slides.count == 2 && gallery.slides[0]?.coverKey == portrait && gallery.slides[1]?.coverKey == album,
          "Artist: real portrait first and no duplicate album in the shared gallery")
    page.savedPortrait = nil
    let fallback = ArtistPortrait(name: "North", page: page, height: 108, scroll: ArtistScroll())
    check(fallback.slides.count == 2 && fallback.slides[0] == nil && fallback.slides[1]?.coverKey == album,
          "Artist: initials stay first when only a record sleeve is available")
    check(StudioCollectionData(title: "North", profile: page).localArtist, "Artist: library only, no empty popular heading")
    page.popular = [second]
    check(!StudioCollectionData(title: "North", profile: page).localArtist, "Artist: show popular songs as soon as available")
    check(StudioRadioSeed.track(second).artist == ArtistLink(name: "Süd") &&
          StudioRadioSeed.track(anonymous).artist == nil, "Studio: offer artist radio only for a named performer")
    testStudioQueue(first, second)
    let query = StudioCollectionQuery(revision: 1, ids: nil, tracks: [first, second, first], text: "", order: .original)
    let online = StudioCollectionSongs.prepare(query, list: nil, snapshot: LibrarySnapshot())
    check(online.total == 195 && online.queue.count == 3 && Set(online.rows.map(\.id)).count == 3,
          "Studio: duplicate song occurrences have stable separate identities")
    let radio = StudioCollectionPlayback.radioQueue(startingAt: 1, in: online.queue)
    check(radio == [second, first, first] && online.queue.first == first,
          "Studio: radio starts with the selected song while preserving duplicates")
    check(StudioCollectionPlayback.radioQueue(startingAt: 0, in: []).isEmpty,
          "Studio: an empty station cannot start a phantom track")
    let sorted = StudioCollectionQuery(revision: 1, ids: nil, tracks: query.tracks, text: "north янв", order: .title)
    let matches = StudioCollectionSongs.prepare(sorted, list: nil, snapshot: LibrarySnapshot())
    check(matches.visible == ["one", "one"] && matches.rows.last?.id == online.rows.last?.id,
          "Studio: local search combines artist and title without renumbering matches")

    var snapshot = LibrarySnapshot()
    snapshot.items["one"] = LibraryItem(id: "one", title: first.title, artist: "North", album: "", playable: first)
    snapshot.items["two"] = LibraryItem(id: "two", title: second.title, artist: "Süd", album: "", playable: second)
    snapshot.items["gone"] = LibraryItem(id: "gone", title: "Unavailable", artist: "", album: "", playable: nil)
    let list = LibraryPlaylist(id: "p", title: "List", entries: [
        PlaylistEntry(trackID: "one", position: 0, addedAt: 1),
        PlaylistEntry(trackID: "gone", position: 1, addedAt: 2),
        PlaylistEntry(trackID: "two", position: 2, addedAt: 3)
    ])
    let local = StudioCollectionQuery(revision: 1, ids: list.entries.map(\.trackID), tracks: [], text: "", order: .newest)
    let result = StudioCollectionSongs.prepare(local, list: list, snapshot: snapshot)
    check(result.total == nil && result.visible == ["two", "gone", "one"] && result.queue.map(\.id) == ["two", "one"],
          "Studio: unavailable songs stay visible but never enter playback or a misleading total")
    check(result.queue.allSatisfy { $0.playlistID == "p" } && first.playlistID == nil,
          "Studio: only queue copies carry the playlist attribution")
    let narrowed = result.filtered("sud")
    check(narrowed.visible == ["two"] && narrowed.filtered("").visible == result.visible,
          "Studio: clearing a local filter restores all entries in the selected order")
    let filtered = StudioCollectionQuery(revision: 1, ids: local.ids, tracks: [], text: "sud", order: .newest)
    let reordered = StudioCollectionQuery(revision: 1, ids: local.ids, tracks: [], text: "sud", order: .title)
    check(!filtered.canUseResults(from: nil) && !filtered.canUseResults(from: local) &&
          !local.canUseResults(from: filtered) && !reordered.canUseResults(from: filtered) &&
          filtered.canUseResults(from: filtered),
          "library: select all and play wait for the requested filter and order, including clearing a filter")
    check(local.sameSource(local) && !local.sameSource(sorted), "Studio: never reuse ordering across collections")
    let oldest = StudioCollectionQuery(revision: 1, ids: ["one", "two", "one"], tracks: [], text: "", order: .oldest)
    let library = StudioCollectionSongs.prepare(oldest, list: nil, snapshot: snapshot)
    check(library.rows.map(\.id.occurrence) == [1, 0, 0] && library.queue.map(\.id) == ["one", "two", "one"],
          "library: oldest reverses the source even without playlist timestamps, preserving duplicate identities")
    var repaired = narrowed
    var changed = second
    changed.coverURL = "replacement"
    snapshot.items["two"] = LibraryItem(id: "two", title: changed.title, artist: "Süd", album: "", playable: changed)
    repaired.refreshArtwork(from: snapshot)
    check(repaired.visible == narrowed.visible && repaired.rows.first?.track?.coverURL == "replacement" &&
          repaired.queue.first?.coverURL == "replacement" && repaired.queue.first?.playlistID == "p" &&
          repaired.filtered("").visible == result.visible && repaired.ordered.first?.track?.coverURL == "replacement",
          "library: a repaired cover updates filtered rows, playback and unfiltered data without changing order")
    var newer = local
    newer.artworkRevision += 1
    check(newer != local && newer.sameSource(local), "library: artwork updates reuse the order and refresh visible covers")
    check(newer.canUseResults(from: local), "library: cover repairs keep collection actions available")
    newer.playlistID = "another"
    check(!newer.sameSource(local), "library: different playlists cannot reuse playback attribution")
}
