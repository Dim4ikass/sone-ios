// What keeps the app fast, as far as it is made of numbers: series of skips, the sheet of the player, and the memory for
// pictures. Built and started together with tests.swift.
import Foundation

@MainActor
func testPerformance() {
    testSkips()
    testSheet()
    testPictures()
    testMeters()
}

// MARK: - Series of skips

/// Which songs are opened, and when, for taps at the given times. Follows the rule of `AudioEngineManager.skip`: a later step waits
/// for `window` and is called off by the next tap.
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
    check(single.map(\.song) == [1] && single.first?.time == 5, "skips: a single tap opens its song at once")
    let series = opened(tapsAt: (0..<10).map { 5 + Double($0) * 0.12 })
    check(series.map(\.song) == [1, 10], "skips: a series opens its first song and the one on which it ends")
    check(abs((series.last?.time ?? 0) - (5 + 9 * 0.12 + SkipCoalescer.window)) < 0.0001, "skips: the last one opens after the pause")
    check(opened(tapsAt: (0..<8).map { Double($0) * 0.239 }).map(\.song) == [1, 8], "skips: a slow series opens nothing in the middle")
    check(opened(tapsAt: [0, 0.24, 0.48]).map(\.song) == [1, 2, 3], "skips: from 240 ms on every tap stands alone")
    check(opened(tapsAt: [0, 0.1, 1, 1.1]).map(\.song) == [1, 2, 3, 4], "skips: the next series begins at once again")
    check((0.2...0.25).contains(SkipCoalescer.window), "skips: the pause is about 200 ms")
}

// MARK: - Sheet of the player

private func testSheet() {
    let steps = (-1...101).map { SheetMotion.translation(CGFloat($0) / 100, height: 900) }
    check(steps[0] == 0 && steps[1] == 0 && steps[101] == 900 && steps[102] == 900,
          "sheet: overshoot cannot expose the edge")
    check(zip(steps, steps.dropFirst()).allSatisfy { $1 >= $0 && $1 - $0 < 9.001 },
          "sheet: uninterrupted translation through the last frame")
    check(SheetMotion.dim(at: 1) == 0 && SheetMotion.dim(at: -0.1) == SheetMotion.backdropDim
        && abs(SheetMotion.dim(at: 0.5) - SheetMotion.backdropDim / 2) < 0.0001, "sheet: dims smoothly behind the player")
    check(!SheetMotion.closes(offset: 110, velocity: 0) && SheetMotion.closes(offset: 110.5, velocity: 0), "sheet: closes beyond 110 points")
    check(!SheetMotion.closes(offset: 50, velocity: 400) && SheetMotion.closes(offset: 50, velocity: 401), "sheet: a flick that would lead beyond 150")
    check(!SheetMotion.closes(offset: 300, velocity: -400), "sheet: a flick up keeps it open")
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
