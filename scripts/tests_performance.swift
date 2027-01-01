// What keeps the app fast, as far as it is made of numbers: series of skips, the sheet of the player, and the memory for
// pictures. Built and started together with tests.swift.
import Foundation
import UIKit

@MainActor
func testPerformance() {
    testSkips()
    testPlayerColors()
    testQueueProgressCost()
    testSheet()
    testArtworkFlight()
    testProgress()
    testHeader()
    testScrapbookLayout()
    testPictures()
    testMeters()
}

@MainActor
private func testPlayerColors() {
    let theme = ThemeManager()
    func sample(_ color: RGB) -> ColorSampler.Result {
        .init(accent: color, brightness: 0.5, tones: CoverTones(pixels: [color]))
    }
    let warm = sample(RGB(0xCD6132))
    let cool = sample(RGB(0x207ACD))
    theme.awaitCover(key: "first")
    check(theme.cover == nil, "palette: initial load has no previous color")
    theme.finishCover(warm, key: "first")
    theme.awaitCover(key: "second")
    check(theme.cover == warm, "palette: a cache miss does not reveal the wallpaper")
    theme.awaitCover(key: "third")
    theme.finishCover(cool, key: "second")
    theme.finishCover(nil, key: "second")
    check(theme.cover == warm, "palette: late artwork and failures cannot change the background")
    theme.finishCover(cool, key: "third")
    check(theme.cover == cool, "palette: the latest skip replaces the held colors directly")
    theme.awaitCover(key: "first")
    theme.finishCover(nil, key: "first")
    check(theme.cover == warm, "palette: cached colors survive a failed reload")
    theme.awaitCover(key: "missing")
    theme.finishCover(nil, key: "missing")
    check(theme.cover == nil, "palette: confirmed missing artwork restores the fallback")
    theme.awaitCover(key: "third")
    theme.awaitCover(key: "pending")
    theme.clearCover()
    theme.finishCover(warm, key: "pending")
    check(theme.cover == nil, "palette: a track without artwork invalidates in-flight colors")
    check(CoverEntrance(entering: true, back: true).scale > 1 && CoverEntrance.defaultValue.scale == 1,
          "skip: cover pixels fill the mask from the first frame")
}

@MainActor
private func testArtworkFlight() {
    let slots = ArtworkSlots()
    let original = song(1, cover: nil, file: "A")
    let replacement = song(1, cover: nil, file: "B")
    guard let first = UIImage(systemName: "music.note"), let late = UIImage(systemName: "star") else {
        return check(false, "flight: synthetic artwork")
    }
    let pinned = HeldImage()
    check(pinned.upgrade(first, for: "A") && !pinned.upgrade(first, for: "A"),
          "Control Center: only refreshed artwork republishes metadata")
    ImageMemory.keep(first, "A", .full)
    ImageMemory.remove("A")
    check(pinned.image(for: "A") === first && pinned.image(for: "B") == nil,
          "Control Center: eviction keeps the current cover and never leaks into another song")
    check(pinned.upgrade(late, for: "B") && pinned.image(for: "A") == nil,
          "Control Center: a different key replaces the retained image")
    pinned.release()
    check(pinned.image(for: "B") == nil, "Control Center: stop releases artwork")
    check(slots.image(for: original) == nil, "flight: no stale artwork before loading")
    check(slots.displayed(for: original) == nil, "flight: an unresolved image stays a skeleton")
    slots.rememberMini(late, for: original)
    check(slots.displayed(for: original) === late && slots.displayed(for: replacement) == nil,
          "flight: reuse the visible preview before the full cover is available")
    slots.accept(first, for: original)
    check(slots.displayed(for: original) === first, "flight: the resolved cover takes priority over a preview")
    check(slots.image(for: original) === first && slots.image(for: replacement) == nil &&
          slots.image(for: song(2, cover: nil, file: "A")) == nil, "flight: the song and source must both match")
    slots.accept(late, for: replacement)
    check(slots.image(for: replacement) === late, "flight: late artwork replaces its placeholder while held")
    slots.reset()
    check(slots.image(for: replacement) == nil, "flight: releasing the sheet releases the image")
    let mini = CGRect(x: 38, y: 742, width: 44, height: 44)
    let full = CGRect(x: 24, y: 105, width: 340, height: 340)
    let host = CGRect(x: 14, y: 12, width: 390, height: 840)
    guard let path = ArtworkPath(mini: mini, full: full, host: host) else { return check(false, "flight: valid anchors") }
    func frame(_ t: CGFloat) -> CGRect { path.frame(at: t, travel: 840) }
    check(frame(-0.02) == full && frame(1.02) == CGRect(x: 24, y: 730, width: 44, height: 44),
          "flight: interpolated endpoints include safe areas and clamp spring overshoot")
    let travel: [CGFloat] = [1, 0.75, 0.2, 0.65, 0.75, 0.5, 0]
    let frames = travel.map(frame)
    check(frames[1] == frames[4] && frames[2].width > frames[3].width && frames[1].width < 192 && frames[1].width > 44,
          "flight: reversing a drag retraces the same geometry")
    check(!ArtworkPath.travelling(0.75, mounted: true, reduced: true) &&
          !ArtworkPath.travelling(0.75, mounted: false, reduced: false),
          "flight: only the regular cover for reduced motion or unavailable anchors")
    check(ArtworkPath(mini: .zero, full: full, host: host) == nil,
          "flight: no ghost artwork when the mini player is absent")
    for t: CGFloat in [0.001, 0.05, 0.1, 0.25, 0.45, 0.5, 0.5001, 0.75, 0.45, 0.25, 0.99, 1] {
        check(ArtworkPath.travelling(t, mounted: true, reduced: false) && frame(t).width < full.width,
              "flight: one owner throughout the movement")
    }
    let h: CGFloat = 0.0001
    for point: CGFloat in [0.05, 0.5, ArtworkPath.arrival] {
        let left = frame(point - h), now = frame(point), right = frame(point + h)
        let dx = abs(right.width + left.width - 2 * now.width)
        let dy = abs(right.minY + left.minY - 2 * now.minY)
        check(dx / h < 1 && dy / h < 1, "flight: continuous size and velocity at reversal, midpoint and arrival")
    }
    for ratio: CGFloat in [0.4, 0.5, 0.9] {
        let host = CGRect(x: 0, y: 0, width: 320, height: 480)
        let mini = CGRect(x: 12, y: host.height * ratio, width: 44, height: 44)
        guard let tiny = ArtworkPath(mini: mini, full: full, host: host) else { return check(false, "compact flight") }
        var previous = full
        for index in 1...100 {
            let frame = tiny.frame(at: CGFloat(index) / 100, travel: host.height)
            check(frame.minY.isFinite && frame.minY >= previous.minY && frame.width <= previous.width,
                  "flight: compact hosts approach the mini monotonically")
            previous = frame
        }
        check(previous == mini, "flight: compact host arrives exactly")
    }
    check(NeonCoverEdge.depth(360) == 40 && NeonCoverEdge.depth(540) == 56,
          "Neon: only the lower strip is softened")
    check(StreamDecoder.initialBufferCount(at: 0) == 2 && StreamDecoder.initialBufferCount(at: 12) == 4,
          "stream: initial playback primes less than recovery and seeking")
    let crop = CGRect(x: 0, y: 0, width: 390, height: 325)
    let neon = ArtworkPath(mini: mini, full: crop, host: host)
    let expected = 325 - (325 - 44) * path.progress(0.75)
    let actual = neon?.frame(at: 0.75, travel: 840).height ?? 0
    check(neon?.frame(at: 0, travel: 840) == crop && abs(actual - expected) < 0.001,
          "flight: a full-width crop keeps its top and interpolates its height")
    for landscape in [true, false] {
        let arc = SilkArc(side: 320, landscape: landscape)
        let picture = arc.coverFrame
        guard let vinyl = ArtworkPath(mini: mini, full: picture, host: host) else { return check(false, "vinyl anchor") }
        check(vinyl.frame(at: 0, travel: 840) == picture && vinyl.frame(at: 1, travel: 840) == path.mini,
              "vinyl: measure the visible artwork rather than the groove ring")
        check(abs(picture.width / arc.discFrame.width - 0.905) < 0.00001 &&
              picture.minX < 0 && picture.minY < 0 && picture.maxX < 320 && picture.maxY < 320,
              "vinyl: visible motif with room for grooves and rim")
    }
    check(frame(0.87) != path.mini && frame(0.98) == path.mini, "flight: the mini and cover arrive together")
    check(ArtworkPath.angle(time: 195, origin: 195, closure: 0) == 90 &&
          ArtworkPath.angle(time: 195, origin: 195, closure: 0.5) == 0 &&
          ArtworkPath.angle(time: 195, origin: 195, closure: 0.25) == 45,
          "vinyl: unwind only the visible angle, before the mask leaves the circle")
    check(SeekPreview.horizontal(0, width: 320) == 52 && SeekPreview.horizontal(320, width: 320) == 268,
          "seek: keep the time preview inside both edges")
}

// MARK: - Series of skips

/// Only secondary metadata is coalesced. The transport and visible artwork follow each tap immediately.
private func opened(tapsAt times: [TimeInterval]) -> [(song: Int, time: TimeInterval)] {
    var skips = SkipCoalescer()
    var queue = PlaybackQueue()
    queue.start((0..<40).map { song($0, cover: nil) }, at: 0)
    var opened: [(song: Int, time: TimeInterval)] = []
    var waiting: (song: Int, time: TimeInterval)?
    for time in times {
        if let due = waiting, due.time <= time { opened.append(due) }
        waiting = nil
        if let next = queue.skipTarget { queue.move(to: next) }
        let number = Int(queue.current?.id ?? "") ?? -1
        switch skips.tap(at: time) {
        case .now: opened.append((number, time))
        case .later: waiting = (number, time + SkipCoalescer.window)
        }
    }
    if let waiting { opened.append(waiting) }
    return opened
}

private func testSkips() {
    let single = opened(tapsAt: [5])
    check(single.map(\.song) == [1] && single.first?.time == 5, "skips: a single tap requests metadata at once")
    let series = opened(tapsAt: (0..<10).map { 5 + Double($0) * 0.12 })
    check(series.map(\.song) == [1, 10], "skips: only the first and final metadata requests survive a burst")
    check(abs((series.last?.time ?? 0) - (5 + 9 * 0.12 + SkipCoalescer.window)) < 0.0001, "skips: the last metadata request runs after the pause")
    check(opened(tapsAt: (0..<8).map { Double($0) * 0.239 }).map(\.song) == [1, 8], "skips: a slow series skips intermediate metadata requests")
    check(opened(tapsAt: [0, 0.24, 0.48]).map(\.song) == [1, 2, 3], "skips: from 240 ms on every tap stands alone")
    check(opened(tapsAt: [0, 0.1, 1, 1.1]).map(\.song) == [1, 2, 3, 4], "skips: the next series begins at once again")
    check((0.2...0.25).contains(SkipCoalescer.window), "skips: the pause is about 200 ms")
}

private func testQueueProgressCost() {
    let a = song(1, cover: nil)
    let b = song(2, cover: nil)
    var queue = PlaybackQueue()
    queue.start([a, b, a, b], at: 0)
    check(queue.neighbors.map(\.id) == [b.id], "cover prefetch: skip duplicates and the playing track")
    let distinct = (0..<12).map { song($0, cover: nil) }
    queue.start(distinct, at: 2)
    check(queue.neighbors.map(\.id) == ["3", "1", "4", "5", "6", "7", "8", "9", "10"],
          "cover prefetch: both swipe targets before the remaining forward skips")
    queue.move(to: 11)
    check(queue.neighbors.map(\.id) == ["10"], "cover prefetch: no wrap with repeat off")
    queue.repeatMode = .all
    check(queue.neighbors.map(\.id) == ["0", "10", "1", "2", "3", "4", "5", "6", "7"],
          "cover prefetch: eight forward skips across the repeat boundary")
    queue.repeatMode = .off
    queue.start(Array(repeating: a, count: 50_000), at: 24_999)
    var snapshot = PlaybackMemory.Snapshot()
    let first = snapshot.update(queue)
    check(first?.list.count == 50_000 && snapshot.layoutID == queue.layoutID, "resume: capture the original large queue")
    let key = queue.layoutID
    check((0..<100).allSatisfy { _ in snapshot.update(queue) == nil }, "resume: progress never serializes the same queue again")
    queue.move(to: 25_000)
    check(snapshot.update(queue)?.index == 25_000 && key == snapshot.layoutID, "resume: repeated IDs preserve their position")
    queue.repeatMode = .all
    check(snapshot.update(queue)?.repeatMode == .all && key == snapshot.layoutID, "resume: repeat updates metadata only")
    queue.show(covers: [a.id: "test"])
    check(snapshot.update(queue) == nil, "resume: artwork repair does not write a playback queue")
    queue.start([b, a], at: 0)
    check(snapshot.update(queue)?.list.first?.id == b.id && key != snapshot.layoutID, "resume: a new queue invalidates the snapshot")
    let before = queue.layoutID
    queue.apply([1, 0])
    check(snapshot.update(queue)?.order == [1, 0] && before != snapshot.layoutID, "resume: late smart shuffle updates the saved order")
    var corrupt = queue.memory
    corrupt.order = [1, 1]
    let repaired = PlaybackQueue(corrupt, tracks: [a.id: a, b.id: b])
    check(repaired?.positions == [0, 1], "resume: corrupt duplicate positions fall back to the original order")
}

// MARK: - Sheet of the player

private func testSheet() {
    let steps = (-1...101).map { SheetMotion.translation(CGFloat($0) / 100, height: 900) }
    check(steps[0] == 0 && steps[1] == 0 && steps[101] == 900 && steps[102] == 900,
          "sheet: overshoot cannot expose the edge")
    check(zip(steps, steps.dropFirst()).allSatisfy { $1 >= $0 && $1 - $0 < 9.001 },
          "sheet: uninterrupted translation through the last frame")
    for studio in [true, false] {
        let dock = SheetMotion.dockOpacity(0.7, reduced: false)
        let sheet = SheetMotion.opacity(at: 0.7, fades: false, docked: studio)
        check(sheet > 0 && sheet < 1 && dock > 0 && dock < 1 && dock + sheet >= 1,
              "dock: mini, controls and navigation are coordinated before landing")
    }
    check(!SheetMotion.closes(offset: 110, velocity: 0) && SheetMotion.closes(offset: 110.5, velocity: 0), "sheet: closes beyond 110 points")
    check(!SheetMotion.closes(offset: 50, velocity: 400) && SheetMotion.closes(offset: 50, velocity: 401), "sheet: a flick that would lead beyond 150")
    check(!SheetMotion.closes(offset: 300, velocity: -400), "sheet: a flick up keeps it open")
    check(SheetMotion.resumesOpen(start: 0.81, translation: -42, velocity: 0) &&
          !SheetMotion.resumesOpen(start: 0.17, translation: 10, velocity: 150),
          "sheet: a reverse gesture starts at the displayed position in either direction")
    check(SheetMotion.resumesOpen(start: 0.36, translation: 2, velocity: 0) &&
          !SheetMotion.resumesOpen(start: 0.76, translation: -2, velocity: 0),
          "sheet: releasing a caught spring with no momentum settles at its nearer endpoint")
}

@MainActor
private func testProgress() {
    func cadence(_ lift: PlayerLift, mini: Bool, active: Bool = true) -> PlaybackCadence {
        PlaybackCadence.resolve(compact: mini, mounted: lift.mounted, settled: lift.settled, active: active)
    }
    let router = AppRouter()
    let unknown = PlaybackSample(position: 76, duration: 0)
    check(unknown.time == 76 && unknown.fraction == 0, "progress: preserve restored time before duration arrives")
    check(PlaybackSample(position: 76, duration: 200, preview: 0.8).time == 160 &&
          PlaybackSample(position: 77, duration: 200).time == 77, "progress: cancelled drag returns to the live time")
    check(PlaybackSample(position: .nan, duration: .infinity).fraction == 0 &&
          PlaybackSample(position: 301, duration: 300).time == 300, "progress: handle invalid and end positions")
    check(PlaybackCadence.resolve(compact: true, mounted: true, settled: true, active: true) == .stopped &&
          PlaybackCadence.resolve(compact: false, mounted: true, settled: true, active: true) == .steady,
          "progress: only the visible clock ticks once open")
    for studio in [false, true] {
        let lift = PlayerLift(studio: studio)
        lift.travel = 800
        for cycle in 0..<10 {
            check(cadence(lift, mini: true) == .steady && cadence(lift, mini: false) == .stopped,
                  "progress: closed player leaves only the mini clock")
            check(lift.beginPull(fromMini: true), "progress: a fresh mini gesture owns this lift")
            var previous = 73.0 + Double(cycle)
            for offset in [-40, -255, -640, -450, -710, -55] {
                let pan = PanValue(start: .zero, screenStart: .zero, translation: CGPoint(x: 0, y: CGFloat(offset)), velocity: .zero)
                lift.pull(pan, fromMini: true)
                let time = previous + 1.0 / 120
                let sample = PlaybackSample(position: time, duration: 240)
                check(cadence(lift, mini: true) == .moving && cadence(lift, mini: false) == .moving &&
                      PlaybackCadence.moving.interval == nil && sample.time == time && sample.fraction > previous / 240,
                      "progress: the first frame and both directions of a lift use the live position")
                check(cadence(lift, mini: true, active: false) == .stopped &&
                      cadence(lift, mini: false, active: false) == .stopped, "progress: no ticks while inactive or paused")
                check(SheetMotion.opacity(at: lift.sheet.closure, fades: true, docked: studio) > 0,
                      "progress: reduce motion reveals the same live controls")
                previous = sample.time
            }
            lift.dismissIfEmpty(track: nil, live: false, router: router)
        }
    }
}

private func testHeader() {
    check(ScrollHeader.tabInset(safeTop: 59) == 59 && 44 + ScrollHeader.tabInset(safeTop: 0) == 44,
          "tabs: reserve status space once even when the parent already moved by 44")
    check(ScrollHeader.tabInset(safeTop: -8) == 0 && ScrollHeader.tabInset(safeTop: 0) == 0,
          "tabs: no artificial strip in landscape or a displaced window")
    for top: CGFloat in [0, 52, 116, 164] {
        let frame = CGRect(x: 0, y: top, width: 390, height: 600)
        check(ScrollHeader.viewport(in: frame, bottom: 0) == frame,
              "header: a fixed control row and sheet use disjoint bounds")
        let viewport = ScrollHeader.viewport(in: frame, bottom: 118)
        check(viewport.minY == top && viewport.maxY == frame.maxY + 118 && viewport.width == frame.width,
              "header: stop at the header and preserve visible content between floating bottom controls")
    }
}

private func testScrapbookLayout() {
    let phone = ScrapbookLayout(width: 390, height: 699, bodySize: 17)
    let small = ScrapbookLayout(width: 320, height: 496, bodySize: 17)
    let largeText = ScrapbookLayout(width: 375, height: 595, bodySize: 34)
    check(abs(phone.side / 390 - 0.84) < 0.001 && abs(phone.tapeWidth / phone.side - 0.25) < 0.001,
          "Scrapbook: the print and tape keep their proportions")
    check(small.side < phone.side && small.captionGap < phone.captionGap && small.transportGap < phone.transportGap,
          "Scrapbook: short screens reclaim space for the transport")
    check(largeText.side < ScrapbookLayout(width: 375, height: 595, bodySize: 17).side,
          "Scrapbook: larger type receives more vertical space")
    for layout in [small, phone, largeText] {
        check(layout.top + 8 > layout.tapeWidth * 0.14 && layout.transportGap > 8,
              "Scrapbook: both tape strips clear the preceding controls")
    }
}

// MARK: - Pictures

private final class Picture {}

private func testPictures() {
    typealias Size = CoverImageCache.Size
    let hash = "0123456789abcdef0123456789abcdef"
    let medium = "https://cdn-images.dzcdn.net/images/cover/\(hash)/250x250-000000-80-0-0.jpg"
    let big = medium.replacingOccurrences(of: "250x250", with: "500x500")
    let empty = medium.replacingOccurrences(of: hash, with: "")
    check(CoverAddress.candidates(big, for: .card) == [big, medium] &&
          CoverAddress.candidates(medium, for: .row) == [medium, big], "covers: independent fallback sizes without duplicates")
    check(!RemoteCovers.isAllowed(empty), "covers: no request for a missing Deezer image ID")
    let mirror = medium.replacingOccurrences(of: "cdn-images.", with: "e-cdns-images.")
    check(CoverAddress.alternate(medium) == mirror && CoverAddress.alternate(mirror) == medium,
          "covers: retry the other Deezer CDN without changing image ID or size")
    check(CoverAddress.alternate(medium + "?sign=test") == nil && CoverAddress.alternate(empty) == nil &&
          CoverAddress.alternate("https://cdn-images.dzcdn.net.invalid/images/cover/1") == nil,
          "covers: no mirror for invalid or signed artwork")
    func album(_ json: String) -> String? {
        guard let row = try? JSON(Data(json.utf8)) else { return nil }
        return Deezer.albumCover(row)
    }
    check(album(#"{"cover_medium":"\#(empty)","cover_big":"\#(big)"}"#) == big,
          "covers: unusable default does not hide alternative release artwork")
    check(album(#"{"md5_image":"\#(hash)"}"#) == medium &&
          album(#"{"md5_image":"../invalid","cover_big":"https://example.com/art"}"#) == nil,
          "covers: only a complete image ID can supply the missing cover")
    check(ImageMemory.cost(width: 192, height: 192) == 147_456 && ImageMemory.cost(width: 800, height: 450) == 1_440_000
        && ImageMemory.cost(width: -1, height: 5) == 0, "pictures: four bytes for every pixel")
    check(ImageMemory.smallLimit / ImageMemory.cost(width: 192, height: 192) >= 150, "pictures: many screens of rows fit into the memory")
    check(ImageMemory.smallLimit + ImageMemory.largeLimit <= 80 * 1024 * 1024, "pictures: at most 80 MB in total")
    check([40, 50, 58, 64].allSatisfy { Size.covering($0) == .row } && [96, 110, 140, 200].allSatisfy { Size.covering($0) == .card }
        && Size.covering(201) == .full && Size.covering(1000) == .full, "pictures: the smallest size that fills the place")
    check(Size.row.sharp == [.row, .card, .full] && Size.full.sharp == [.full], "pictures: what is sharp enough")
    check(Size.row.substitutes == [.row, .card, .full] && Size.card.substitutes == [.card, .full, .row]
        && Size.full.substitutes == [.full, .card, .row], "pictures: what stands in, sharp ones first")

    let cache = ByteCache<Picture>(limit: 1000)
    for number in 0..<20 { cache.keep(Picture(), "\(number)", cost: 100) }
    let left = (0..<20).filter { cache.value("\($0)") != nil }.count
    check(left > 0 && left <= 10, "pictures: the limit counts bytes, \(left) of 20 are left")
    cache.keep(Picture(), "last", cost: 100)
    cache.remove("last")
    check(cache.value("last") == nil, "pictures: one can be removed")
    cache.clear()
    check((0..<20).allSatisfy { cache.value("\($0)") == nil }, "pictures: nothing is left after a memory warning")
}

// MARK: - Lists

@MainActor
private func testMeters() {
    let memo = Memo<ArrangeKey, [Int]>()
    var count = 0
    func sorted(_ revision: Int, _ text: String = "") -> [Int] {
        memo(ArrangeKey(revision: revision, order: .title, text: text)) {
            count += 1
            return [3, 1, 2].sorted()
        }
    }
    check(sorted(1) == [1, 2, 3] && sorted(1) == [1, 2, 3] && count == 1, "lists: sorted once for the same library")
    _ = (sorted(2), sorted(2, "a"), sorted(2, "a"))
    check(count == 3, "lists: sorted again for another library or another search")
}
