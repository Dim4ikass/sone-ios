import Foundation

@MainActor
func testStudio() {
    testPlaylistOrders()
    let router = AppRouter()
    router.open(.recents)
    router.select(.search)
    router.open(.category(.artists))
    router.select(.library)
    router.open(.playlist("a"))
    router.quickAdd = .menu
    check(router.tab == .library && router[path: .library] == [.playlist("a")], "Studio: create overlays current tab")
    router.quickAdd = nil
    router.select(.search)
    check(router[path: .search] == [.category(.artists)], "Studio: tab resumes its own detail")
    router.select(.search)
    check(router.isAtFirstScreen && router[path: .home] == [.recents] && router[path: .library] == [.playlist("a")],
          "Studio: second tap pops only the selected tab")
    router.isPlayerPresented = true
    router.open(.playlist("b"))
    check(!router.isPlayerPresented && router[path: .search] == [.playlist("b")], "Studio: player link opens selected stack")
    let artist = AppRoute.artist(ArtistLink(name: "Example"))
    router.open(artist)
    router.open(artist)
    check(router[path: .search] == [.playlist("b"), artist], "Studio: repeated artist taps add one destination")
    router[path: .search].removeLast()
    check(router[path: .search] == [.playlist("b")], "Studio: one back navigation restores the playlist")

    let portrait = StudioLayout(width: 402, height: 874, top: 62, bottom: 34)
    check(!portrait.landscape && portrait.cover == 354 && abs(portrait.above - 52) < 1 &&
          abs(portrait.below - 70) < 1, "Studio: cover and spacing at reference size")
    let compact = StudioLayout(width: 320, height: 568, top: 20, bottom: 0)
    check(compact.above == 0 && compact.below == 0 && compact.cover <= 272, "Studio: short screen sheds gaps first")
    let wide = StudioLayout(width: 790, height: 402, top: 0, bottom: 20)
    check(wide.landscape && wide.cover <= 318, "Studio: landscape cover fits alongside transport")

    func pan(_ x: CGFloat = 0, _ y: CGFloat = 0, vx: CGFloat = 0, vy: CGFloat = 0) -> PanValue {
        PanValue(start: .zero, screenStart: .zero, translation: CGPoint(x: x, y: y), velocity: CGPoint(x: vx, y: vy))
    }
    let diagonal = CGPoint(x: 110, y: 100)
    check(!StudioMotion.horizontal(diagonal) && !StudioMotion.vertical(diagonal), "Studio: diagonal has no owner")
    check(StudioMotion.horizontal(CGPoint(x: -125, y: 100)), "Studio: horizontal threshold")
    check(StudioMotion.vertical(CGPoint(x: -80, y: 110)), "Studio: vertical threshold")
    check(StudioMotion.grip(live: -140, target: -180, pitch: 180) == 40
        && StudioMotion.grip(live: 140, target: 180, pitch: 180) == -40,
          "Mini player: re-grab a settling skip from either side without a jump")
    check(StudioMotion.grip(live: -36, target: 0, pitch: 180) == -36
        && StudioMotion.grip(live: 184, target: 180, pitch: 180) == 0,
          "Mini player: a cancelled swipe keeps the visible offset and ignores overshoot")
    check(!SheetMotion.opens(nil) && !SheetMotion.opens(pan(0, -39)), "Player: cancelled or short lift")
    check(SheetMotion.opens(pan(0, -40)) && SheetMotion.opens(pan(0, -12, vy: -200)), "Player: drag and flick open")
    check(TabBar.drop(for: 34, studio: true) == 16 && TabBar.drop(for: 34) == 15
        && TabBar.drop(for: 0, studio: true) == 0, "Studio: lower bar still clears the home indicator")
    check(!TabBar.fitsMiniOutput(width: 366) && TabBar.fitsMiniOutput(width: 406),
          "Mini player: preserve room for a title and all three transport controls before adding output")
    check(TabBar.height - 8 >= Metrics.touchTarget && TabBar.studioHeight >= Metrics.touchTarget,
          "Navigation: compact bars retain full-size tap targets")
    check(GalleryBounds.step(-64, velocity: 0, stride: 240) == 1
        && GalleryBounds.step(14, velocity: 450, stride: 240) == -1
        && GalleryBounds.step(44, velocity: -1000, stride: 240) == 0,
          "Design gallery: drag and flick select an adjacent design, a reversal cancels")
    let gallery = GalleryMotion()
    gallery.live.value = 0
    gallery.begin(at: 3)
    check(gallery.shift(-12, stride: 300) == -12, "Gallery: a settled swipe starts without a stale offset")
    check(gallery.finish(pan(-80, vx: -300), stride: 300) == 4,
          "Gallery: use the last finger sample even if the previous sample was short")
    gallery.settle(at: 2, animation: Motion.tab) {
        gallery.live.value = 1.2
        gallery.begin(at: 2)
    }
    check(abs(gallery.shift(-80, stride: 300) - 160) < 0.001 &&
          gallery.finish(pan(-80, vx: -300), stride: 300) == 3,
          "Gallery: catch the moving card without reversing the second swipe")
    gallery.settle(at: 0, animation: Motion.tab) {
        gallery.live.value = 0.8
        gallery.begin(at: 0)
    }
    check(gallery.finish(pan(80, vx: 300), stride: 300) == 0,
          "Gallery: dragging beyond the first page never selects the second")
    for (edge, offset) in [(0, CGFloat(21)), (GalleryBounds.choices.count - 1, CGFloat(-21))] {
        gallery.settle(at: edge, animation: Motion.tab) {
            gallery.live.value = CGFloat(edge) - offset / 300
            gallery.begin(at: edge)
        }
        check(abs(gallery.shift(0, stride: 300) - offset) < 0.001 && gallery.finish(nil, stride: 300) == edge,
              "Gallery: re-grabbing an edge does not apply resistance twice")
    }
    gallery.begin(at: 4)
    check(gallery.finish(nil, stride: 300) == 4 && gallery.finish(pan(-100), stride: 300) == nil,
          "Gallery: a cancelled swipe settles once")
    gallery.begin(at: 2)
    gallery.settle(at: 6, animation: nil) {}
    check(gallery.finish(pan(-140), stride: 300) == nil, "Gallery: a swatch takes priority over an old drag")
    check(SheetMotion.opacity(at: 1, fades: false, docked: true) == 0
        && SheetMotion.opacity(at: 0.8, fades: false, docked: true) == 1
        && SheetMotion.opacity(at: 0.5, fades: true, docked: true) == 0.5, "Studio: blend into the mini or reduce motion")
    let pager = TabPager()
    pager.width = 390
    pager.begin(.library, side: 1)
    pager.drag(to: -250)
    pager.cancelSwipe()
    pager.drag(to: -350)
    check(pager.neighbor == nil && pager.shift == 0, "A navigation tap cancels a stale swipe")
    check(!StudioMotion.closes(99, height: 400, velocity: 0) && StudioMotion.closes(100, height: 400, velocity: 0),
          "Studio: quarter-height dismissal")
    check(StudioMotion.closes(20, height: 400, velocity: 400) && !StudioMotion.closes(120, height: 400, velocity: -400),
          "Studio: projected dismissal respects a reversed drag")

    var queue = PlaybackQueue()
    let one = song(1, cover: nil)
    let two = song(2, cover: nil)
    queue.start([one, one, two], at: 0)
    let first = StudioAnchor(queue)
    check(StudioMotion.neighbor(-1, in: queue) == nil && StudioMotion.neighbor(1, in: queue) == one,
          "Studio: only the real next occurrence at the start")
    check(StudioMotion.step(nil, started: first, queue: queue) == 0, "Studio: a cancelled swipe does not skip")
    check(StudioMotion.step(pan(100), started: first, queue: queue) == 0, "Studio: no previous item at the start")
    check(StudioMotion.step(pan(-80), started: first, queue: queue) == 0, "Studio: short cover swipe")
    check(StudioMotion.step(pan(-81), started: first, queue: queue) == 1, "Studio: left swipe means next")
    check(StudioMotion.step(pan(-20, vx: -350), started: first, queue: queue) == 1, "Studio: left flick means next")
    check(StudioMotion.step(pan(-50), started: first, queue: queue, threshold: 40) == 1 &&
          StudioMotion.step(pan(-40), started: first, queue: queue, threshold: 40) == 0,
          "Mini player: short intentional swipe and threshold")
    check(StudioMotion.step(pan(20, vx: -500), started: first, queue: queue, threshold: 40) == 0,
          "Mini player: reversing the drag does not skip in the opposite direction")
    var changed = queue
    changed.setShuffle(.normal)
    check(StudioMotion.step(pan(-120), started: first, queue: changed) == 0,
          "Mini player: changing shuffle mode invalidates the drag")
    changed = queue
    changed.apply([0, 2, 1])
    check(StudioMotion.step(pan(-120), started: first, queue: changed) == 0,
          "Mini player: a reordered neighbor cannot replace the original preview")
    check(StudioMotion.seek(0.5, duration: 180, started: first, queue: queue) == 90, "Studio: seek maps to duration")
    let thumb = SeekHandle(fraction: 0.25, isCurved: false)
    let drag = SeekDrag(initial: thumb, anchor: first, fraction: 0.25)
    check(drag.preview(in: queue) == 0.25 && drag.preview(in: changed) == nil,
          "seek: a reordered queue immediately releases the display to the playback clock")
    let shift = CGSize(width: 80, height: 0)
    check(drag.time(.zero, width: 320, duration: 180, queue: queue) == nil, "seek: ignore tap even inside thumb")
    check(drag.time(shift, width: 320, duration: 180, queue: queue) == 90, "seek: drag retains pickup offset")
    // The preview must survive until release, even when the playback clock advances under it.
    var preview: SeekDrag? = SeekDrag(initial: SeekHandle(fraction: 13.0 / 261, isCurved: false),
                                      anchor: first, fraction: 151.0 / 261)
    let target = SeekDrag.finish(&preview, pan(138), width: 261, duration: 261, queue: queue)
    check(abs((target ?? 0) - 151) < 0.001 && preview == nil, "seek: 0:13 to 2:31 is committed on release")
    check(SeekDrag.finish(&preview, pan(138), width: 261, duration: 261, queue: queue) == nil,
          "seek: release cannot be applied twice")
    preview = drag
    check(SeekDrag.finish(&preview, nil, width: 320, duration: 180, queue: queue) == nil && preview == nil,
          "seek: interruption clears the preview without a seek")
    SeekDrag.update(&preview, pan(100), width: 320, queue: queue)
    check(preview == nil && SeekDrag.finish(&preview, pan(110), width: 320, duration: 180, queue: queue) == nil,
          "seek: a late movement after cancellation cannot pick up the thumb again")
    preview = SeekDrag(initial: thumb, anchor: first)
    check(preview?.preview(in: queue) == nil, "seek: the clock continues until the first movement")
    SeekDrag.update(&preview, pan(80), width: 320, queue: queue)
    check(preview?.preview(in: queue) == 0.5, "seek: a fresh gesture keeps the original pickup")
    SeekDrag.update(&preview, pan(100), width: 320, queue: changed)
    SeekDrag.update(&preview, pan(120), width: 320, queue: queue)
    check(preview == nil, "seek: restoring the previous queue order cannot revive a cancelled scrub")
    check(StudioMotion.seek(-1, duration: 180, started: first, queue: queue) == 0 &&
          StudioMotion.seek(2, duration: 180, started: first, queue: queue) == 180, "Studio: clamp the seek")
    check(StudioMotion.seek(.nan, duration: 180, started: first, queue: queue) == nil &&
          StudioMotion.seek(0.5, duration: 0, started: first, queue: queue) == nil, "Studio: reject invalid seek")
    queue.move(to: 1)
    check(drag.preview(in: queue) == nil, "seek: duplicate track IDs cannot retain a stale preview")
    check(drag.time(shift, width: 320, duration: 180, queue: queue) == nil, "seek: changed queue cancels drag")
    check(StudioMotion.step(pan(-120), started: first, queue: queue) == 0 &&
          StudioMotion.seek(0.5, duration: 180, started: first, queue: queue) == nil,
          "Studio: automatic transition to a duplicate invalidates both gestures")
    let second = StudioAnchor(queue)
    check(StudioMotion.neighbor(-1, in: queue) == one && StudioMotion.neighbor(1, in: queue) == two,
          "Studio: the mini title and cover preview use the same neighbors")
    check(StudioMotion.step(pan(100), started: second, queue: queue) == -1, "Studio: right swipe means previous")
    let caught = StudioMotion.grip(live: -45, target: 0, pitch: 188)
    let reverse = StudioMotion.grip(live: -138, target: -188, pitch: 188)
    check(reverse == 50 && StudioMotion.step(pan(35), started: second, queue: queue, origin: reverse) == -1,
          "player: catch a committed next transition at its visible position and reverse it")
    check(StudioMotion.step(pan(-35), started: second, queue: queue, threshold: 63, origin: caught) == 1 &&
          StudioMotion.step(pan(70), started: second, queue: queue, threshold: 63, origin: caught) == 0,
          "Mini player: continue a caught drag or reverse it only as far as the visible displacement")
    check(StudioMotion.step(pan(16), started: second, queue: queue, origin: 70) == -1 &&
          StudioMotion.step(pan(-20, vx: 850), started: second, queue: queue, origin: -70) == 0 &&
          StudioMotion.step(nil, started: second, queue: queue, origin: -100) == 0,
          "Studio: a caught cover keeps its offset and respects a reverse flick or cancellation")
    queue.append(song(3, cover: nil))
    check(StudioMotion.step(pan(-120), started: second, queue: queue) == 0, "Studio: queue edit invalidates swipe")
    queue.move(to: 3)
    check(StudioMotion.step(pan(-120), started: StudioAnchor(queue), queue: queue) == 0, "Studio: no skip past last")
    let last = StudioAnchor(queue)
    check(StudioMotion.neighbor(1, in: queue) == nil, "Studio: no art past the end")
    queue.repeatMode = .all
    check(StudioMotion.step(pan(-120), started: last, queue: queue) == 0,
          "Studio: repeat change during drag invalidates the old preview")
    check(StudioMotion.neighbor(1, in: queue) == one, "Studio: next preview wraps with repeat")
    let shuffled = PlaybackQueue(list: [one, two, song(3, cover: nil)], positions: [2, 0, 1],
                                 current: 0, shuffle: .smart, repeatMode: .one)
    check(StudioMotion.neighbor(-1, in: shuffled)?.id == "3" && StudioMotion.neighbor(1, in: shuffled) == two,
          "Studio: smart shuffle preview follows manual transport during repeat one")
    queue.start([one], at: 0)
    check(StudioMotion.neighbor(1, in: queue) == nil && StudioMotion.step(pan(-120), started: StudioAnchor(queue), queue: queue) == 0,
          "Studio: a single item is not its own adjacent cover")
    queue.clear()
    check(StudioMotion.neighbor(1, in: queue) == nil && StudioMotion.neighbor(-1, in: queue) == nil,
          "Studio: clearing the queue releases all preview slots")

    let classic = PlayerLift()
    classic.travel = 800
    check(classic.beginPull(fromMini: true), "Player: the mini can start a lift")
    classic.pull(pan(0, -160), fromMini: true)
    check(!classic.beginPull(fromMini: false), "Player: a second gesture cannot steal the first lift")
    classic.pull(pan(0, 100), fromMini: false)
    classic.release(nil, fromMini: false, router: router, reduced: false)
    check(classic.mounted && classic.sheet.closure == 0.8, "Player: the mini follows the finger before release")
    classic.dismissIfEmpty(track: one, live: false, router: router)
    check(classic.mounted && classic.sheet.closure == 0.8, "Player: stopping radio preserves a paused track during a lift")
    classic.dismissIfEmpty(track: nil, live: false, router: router)
    classic.pull(pan(0, -180), fromMini: true)
    classic.release(pan(0, -160), fromMini: true, router: router, reduced: false)
    check(!classic.mounted && !router.isPlayerPresented && classic.sheet.closure == 1,
          "Player: a late movement and release after radio stops cannot open an empty player")
    check(classic.beginPull(fromMini: true), "Player: another swipe can start when a track returns")
    classic.pull(pan(0, -800), fromMini: true)
    router.isPlayerPresented = true
    router.playerHasEntered = true
    classic.dismissIfEmpty(track: one, live: false, router: router)
    check(classic.mounted && router.playerHasEntered && router.isPlayerPresented,
          "Player: a remote stop returns to the queued track without closing the player")
    classic.dismissIfEmpty(track: nil, live: false, router: router)
    check(!classic.mounted && !classic.opening && !classic.settled && !router.playerHasEntered && !router.isPlayerPresented,
          "Player: a remote stop dismisses a radio-only presentation")
    let lift = PlayerLift(studio: true)
    lift.travel = 700
    check(lift.beginPull(fromMini: true), "Studio: the mini can start a lift")
    lift.pull(pan(0, -160), fromMini: true)
    router.isPlayerPresented = true
    lift.dismissIfEmpty(track: one, live: false, router: router)
    lift.dismissIfEmpty(track: nil, live: true, router: router)
    check(lift.mounted && router.isPlayerPresented, "Studio: a track or live radio keeps the player available")
    lift.dismissIfEmpty(track: nil, live: false, router: router)
    lift.pull(pan(0, -180), fromMini: true)
    lift.release(pan(0, -160), fromMini: true, router: router, reduced: false)
    check(!lift.mounted && !lift.opening && !router.isPlayerPresented && lift.sheet.closure == 1,
          "Studio: losing the source during a lift dismisses it and ignores late release")
}

@MainActor
private func testPlaylistOrders() {
    let suite = "sone.tests.playlistOrders." + UUID().uuidString
    guard let defaults = UserDefaults(suiteName: suite) else { return check(false, "Playlist order: missing test defaults") }
    defer { defaults.removePersistentDomain(forName: suite) }
    let classic = PlaylistOrders(defaults: defaults)
    check(classic[playlist: "a"] == .original, "Playlist order: source order by default")
    classic[playlist: "a"] = .newest
    classic[playlist: "b"] = .artist
    let studio = PlaylistOrders(defaults: defaults)
    check(studio[playlist: "a"] == .newest && studio[playlist: "b"] == .artist,
          "Playlist order: independent choices survive a restart and design change")
    studio[playlist: "a"] = .original
    let reopened = PlaylistOrders(defaults: defaults)
    check(reopened[playlist: "a"] == .original && reopened[playlist: "b"] == .artist,
          "Playlist order: manual reorder only resets its own list")
    reopened.reset()
    check(PlaylistOrders(defaults: defaults)[playlist: "b"] == .original, "Playlist order: app reset clears preferences")
}
