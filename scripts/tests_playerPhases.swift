import Foundation

func testPlayerPhases() {
    check(PlayerSpacing.firstSection(814, bottom: 24, after: 22) == 740 &&
          PlayerSpacing.firstSection(814, bottom: 48, after: 22) == 732 &&
          PlayerSpacing.firstSection(60, bottom: 48, after: 22) == 0,
          "player: reserve a hint of lyrics without shrinking controls or ignoring a deep system bar")
    testSilkVinyl()
    testSeekHandle()
    check(PlayerPanel.lyrics.requiresTrack && PlayerPanel.playlist.requiresTrack &&
          ![PlayerPanel.more, .queue, .equalizer, .speed, .timer].contains(where: { $0.requiresTrack }),
          "Player menu: no track-specific sheet can outlive an empty queue")
    check(SheetMotion.cornerRadius(offset: -5) == 0 && SheetMotion.cornerRadius(offset: 0) == 0,
          "sheet: flat when settled or overshooting")
    check(SheetMotion.cornerRadius(offset: 7) == 7 && SheetMotion.cornerRadius(offset: 100) == 24,
          "sheet: only exposed corners round while moving")
    for (width, height): (CGFloat, CGFloat) in [(320,568), (375,667), (390,844), (393,852), (402,874), (430,932)] {
        let edge = PlayerSpacing.neonCrop(width: width, height: height)
        let sharp = edge - NeonCoverEdge.depth(edge)
        check(height - edge >= 276 && sharp >= height * 0.45 && edge <= width * 1.22,
              "Neon: keep compact controls reachable and limit the crop")
        if height > 667 {
            check(abs(sharp / height - 0.48) < 0.001 && abs((edge + 18) / height - 0.56) < 0.003,
                  "Neon: sharp to 48 percent, then local transition and title")
        }
    }
    for design in AppDesignStyle.allCases {
        check(PlayerSpacing.extra(height: 620, header: 100, cover: 355, design: design) == 0, "compact player: \(design)")
        check(PlayerSpacing.extra(height: 950, header: 110, cover: 380, design: design) == 56, "tall player: \(design)")
    }
    testMixLook()
    testArtistPhase()
    testFadeCurves()
    testCoverSwipe()
    check(PlayerSpacing.coverSide(width: 720, height: 900, design: .neon) == 720 &&
          PlayerSpacing.coverSide(width: 720, height: 900, design: .liquidGlass) <= 512,
          "player: only edge-to-edge art fills the wide portrait viewport")
    check(PlayerSpacing.artInset(side: 300, design: .blockworld) == 13 &&
          PlayerSpacing.artInset(side: 300, design: .aero) == 6,
          "player: flight measures the artwork inside the decorative frame")
    testPlayerStatus()
    let silent = [Float](repeating: 0, count: 32)
    let loud = [Float](repeating: 1, count: 32)
    let measure = SignalEnvelope.measure
    check(measure(silent, silent, 32, 1) == .zero, "PCM silence")
    check(measure(silent, loud, 32, 1) == SignalEnvelope.Levels(repeating: 1), "PCM right channel only")
    check(measure(loud, loud.map { -$0 }, 32, 1)[0] == 1, "opposite stereo does not cancel")
    check(measure([.nan], [.infinity], 1, 1) == .zero, "bad samples")
    check(measure([1,0,0,1], [1,0,0,1], 2, 2)[31] == 0, "PCM stride")
    let meter = SignalEnvelope()
    meter.publish(.init(repeating: 1), at: 1)
    check(meter.read(at: 1.025)[0] > 0 && meter.read(at: 1.025)[0] < 1, "meter attack")
    check(meter.read(at: 1.1)[0] == 1 && meter.read(at: 1.5) == .zero, "meter release")
}

private func testPlayerStatus() {
    let edge = (0..<1024).map { index -> Double in
        let row = index / 32
        let column = index % 32
        return (row < 5 || row > 20) && (column < 8 || column >= 24) ? 1 : 0
    }
    let frame = CGRect(x: 0, y: 0, width: 320, height: 260)
    func light(_ image: [Double], scroll: CGFloat) -> Bool? {
        PlayerStatus.background(image, side: 32, frame: frame.offsetBy(dx: 0, dy: -scroll),
                                width: 320, top: 44, vinylTurn: nil)
    }
    let dark = light(Array(repeating: 0, count: 1024), scroll: 0)
    let late = light(edge, scroll: 0)
    check(dark == false && late == true && light(edge.map { 1 - $0 }, scroll: 0) == false,
          "status: a late cover supersedes the placeholder, only the visible clock and signal areas count")
    check(light(edge, scroll: 100) == false && light(edge, scroll: 210) == true &&
          light(edge, scroll: 245) == nil && light(edge, scroll: 100) == false,
          "status: sample the real crop through the last visible row and reverse")
    check(PlayerStatus.requested(dark, settled: true, active: true, covered: false) == false &&
          PlayerStatus.requested(late, settled: true, active: true, covered: true) == nil &&
          PlayerStatus.requested(late, settled: true, active: true, covered: false) == true,
          "status: lyrics release the override; closing them uses the image that just arrived")
    let disc = CGRect(x: -100, y: -100, width: 520, height: 520)
    let split = [Double](repeating: 1, count: 512) + [Double](repeating: 0, count: 512)
    func vinyl(_ degrees: Double) -> Bool? {
        PlayerStatus.background(split, side: 32, frame: disc, width: 320, top: 44,
                                vinylTurn: PlayerStatus.turn(degrees))
    }
    check(vinyl(0) == true && vinyl(180) == false && vinyl(360) == true,
          "status: Silk reads the rotated portion of one picture, not its overall brightness")
    check(PlayerStatus.turn(0) == PlayerStatus.turn(2) && PlayerStatus.turn(6) == 1,
          "status: vinyl reuses its clock in discrete steps")
}

private func testSeekHandle() {
    let rail = CGRect(x: 0, y: 0, width: 320, height: 32)
    let handle = SeekHandle(fraction: 0.75, isCurved: false)
    let hit = handle.target(in: rail)
    check(hit.contains(CGPoint(x: 240, y: 16)) && !hit.contains(CGPoint(x: 160, y: 16)), "seek only at playhead")
    check(handle.accepts(CGPoint(x: 262, y: 16), in: rail), "seek: 22pt fingertip radius")
    check(!handle.accepts(CGPoint(x: 263, y: 16), in: rail), "seek: rail outside thumb ignores drag")
    check(!handle.accepts(CGPoint(x: 260, y: 30), in: rail), "seek: round hit area rejects diagonal corners")
    check(ThemeManager.trackSampleKey(id: "a", source: "bc") != ThemeManager.trackSampleKey(id: "ab", source: "c"),
          "art cache: track and source form an unambiguous key")
    check(handle.position(CGSize(width: 6, height: 15), width: 320) == 0.75, "vertical motion does not seek")
    check(handle.position(CGSize(width: 3, height: 0), width: 320) == 0.75, "tap jitter does not seek")
    check(handle.position(CGSize(width: -80, height: 0), width: 320) == 0.5, "seek backwards from pickup")
    check(handle.position(CGSize(width: 140, height: 0), width: 320) == 1, "seek clamps to end")
    check(handle.position(CGSize(width: -280, height: 0), width: 320) == 0, "seek clamps to start")

    let silk = SeekHandle(fraction: 0.25, isCurved: true)
    let square = CGRect(x: 0, y: 0, width: 320, height: 320)
    let start = SilkArc(side: 320, landscape: false).point(0.25)
    let end = SilkArc(side: 320, landscape: false).point(0.65)
    let shift = CGSize(width: end.x - start.x, height: end.y - start.y)
    check(silk.target(in: square).contains(start) && !silk.target(in: square).contains(end), "Silk playhead hit area")
    check(silk.accepts(start, in: square) && !silk.accepts(end, in: square), "Silk: seek must start at the thumb")
    check(abs(silk.position(shift, width: 320) - 0.65) < 0.0001, "Silk drag follows arc")
}

private func testFadeCurves() {
    for curve in CrossfadeCurve.allCases {
        func levels(_ progress: Double) -> (rise: Double, fall: Double) {
            TransitionTiming.levels(at: progress, curve: curve)
        }
        check(levels(0) == (0, 1) && levels(1) == (1, 0), "fade curve \(curve): exact at both ends")
        check(levels(-1) == (0, 1) && levels(2) == (1, 0), "fade curve \(curve): stays at its ends")
        let steps = stride(from: 0.0, through: 1, by: 0.05).map(levels)
        check(zip(steps, steps.dropFirst()).allSatisfy { $1.rise >= $0.rise && $1.fall <= $0.fall },
              "fade curve \(curve): never turns back")
        check(stride(from: 0.0, through: 1, by: 0.05).allSatisfy { abs(levels($0).rise - levels(1 - $0).fall) < 1e-9 },
              "fade curve \(curve): both tracks take the same way")
    }
    check(abs(TransitionTiming.levels(at: 0.5).rise - (0.5).squareRoot()) < 1e-9, "fade curve: equal power by default")
    let linear = TransitionTiming.levels(at: 0.25, curve: .linear)
    check(linear == (0.25, 0.75), "fade curve: linear")
    let smooth = TransitionTiming.levels(at: 0.25, curve: .smooth)
    check(smooth == (0.15625, 0.84375), "fade curve: smooth")

    let suite = "sone.tests.fadeCurve"
    guard let defaults = UserDefaults(suiteName: suite) else { return check(false, "fade curve: no defaults") }
    defaults.removePersistentDomain(forName: suite)
    defer { defaults.removePersistentDomain(forName: suite) }
    check(CrossfadeCurve.saved(in: defaults) == .equalPower, "fade curve: the default without a choice")
    CrossfadeCurve.smooth.save(in: defaults)
    check(CrossfadeCurve.saved(in: defaults) == .smooth, "fade curve: the choice is kept")
    defaults.set("unknown", forKey: "playback.crossfadeCurve")
    check(CrossfadeCurve.saved(in: defaults) == .equalPower, "fade curve: an unknown value falls back")
}

private func testCoverSwipe() {
    check(CoverSwipe.step(pull: -100, velocity: 0, side: 300) == 1, "cover: a long pull left goes on")
    check(CoverSwipe.step(pull: 100, velocity: 0, side: 300) == -1, "cover: a long pull right goes back")
    check(CoverSwipe.step(pull: -90, velocity: 0, side: 300) == 0, "cover: up to 30 percent stays")
    check(CoverSwipe.step(pull: -20, velocity: -800, side: 300) == 1, "cover: a flick counts")
    check(CoverSwipe.step(pull: -120, velocity: 2000, side: 300) == 0, "cover: a flick back cancels")
    check(CoverSwipe.step(pull: 0, velocity: 2000, side: 300) == 0, "cover: no pull, no change")
    check(CoverSwipe.shift(pull: -500, isOpen: true, limit: 324) == -324, "cover: not further than one cover")
    check(CoverSwipe.shift(pull: 100, isOpen: false, limit: 324) == 100 * CoverSwipe.resistance,
          "cover: resists at the end of the queue")
}

func testArtistPhase() {
    testReleaseGroups()
    testArtistNumbers()
    check(ScrollHeader.visibility(at: -12) == 1, "artist: a pull leaves the title untouched")
    check(ScrollHeader.visibility(at: 400) == 0, "artist: no duplicate title when the portrait leaves")
}

private func testReleaseGroups() {
    func release(_ id: Int64, _ type: String) -> DeezerRelease {
        DeezerRelease(id: id, title: "Release \(id)", cover: nil, date: nil, type: type)
    }
    let groups = ArtistReleaseGroup.grouped([
        release(1, "single"), release(2, "album"), release(3, "compile"), release(4, "ep"),
        release(5, "single"), release(6, "something new")
    ])
    check(groups.map(\.kind) == [.albums, .singles, .eps, .compilations], "releases: order of the groups")
    check(groups.map { $0.releases.map(\.id) } == [[2, 6], [1, 5], [4], [3]], "releases: order within a group")
    check(ArtistReleaseGroup.grouped([release(1, "ep")]).map(\.kind) == [.eps], "releases: no empty groups")
    check(ArtistReleaseGroup.grouped([]).isEmpty, "releases: nothing to group")
}

private func testArtistNumbers() {
    func play(_ number: Int, plays: Int, seconds: Double, liked: Bool = false, playable: Bool = true) -> ArtistPlay {
        ArtistPlay(id: "\(number)", track: playable ? song(number, cover: nil) : nil, plays: plays,
                   seconds: seconds, isLiked: liked)
    }
    let listening = ArtistListening([
        play(1, plays: 1, seconds: 100),
        play(2, plays: 5, seconds: 500),
        play(3, plays: 0, seconds: 0, liked: true),
        play(4, plays: 9, seconds: 900, playable: false),
        play(5, plays: 5, seconds: 600)
    ])
    check(listening.plays == 20 && listening.minutes == 35 && listening.songs == 4, "artist: numbers")
    check(listening.favorites.map(\.id) == ["3", "5", "2"], "artist: liked first, then most played")
    check(ArtistListening((1...8).map { play($0, plays: 2, seconds: 60) }).favorites.count == 5, "artist: five favorites")
    check(ArtistListening([]).isEmpty, "artist: nothing heard")
}

private func testMixLook() {
    let designs = AppDesignStyle.allCases
    check(MixLook.place(numbered: 1) == 4 && MixLook.place(numbered: 6) == 9 && MixLook.place(numbered: 7) == 4, "numbered mix positions")
    for design in designs {
        var covers = Set<[RGB]>()
        for place in 0..<10 {
            check(MixLook.filename(design, place: place) == "Mix-\(design.rawValue)-\(place).jpg", "Bundled sleeve")
            let look = MixLook.of(design, place: place)
            covers.insert([look.top, look.bottom])
            // The caption stays readable over a white and over a black picture.
            for behind in [RGB.white, RGB.black] {
                let plate = behind.mixed(with: look.plate, amount: look.plateOpacity)
                check(look.ink.contrast(with: plate) >= 4.5, "\(design) \(place)")
            }
            // Aero reserves orange for the daily mix.
            if design == .aero {
                for color in [look.top, look.bottom] {
                    check(place == 1 ? (color.red > color.green && color.green > color.blue) : color.red < max(color.green, color.blue), "aero palette \(place)")
                }
            }
        }
        check(covers.count == 10, "\(design) repeats a cover")
    }
}

private func testSilkVinyl() {
    for side: CGFloat in [184, 200, 270, 390, 430, 560] {
        let label = side - 2 * PlayerSpacing.artInset(side: side, design: .silk)
        check(abs(label - (side - 16) * 0.905) < 0.001, "Silk focus: flight starts at the visible label diameter")
        for wide in [false, true] {
            let arc = SilkArc(side: side, landscape: wide)
            for width: CGFloat in [52, 78] {
                let clock = arc.remainingClock(side: side, width: width)
                let dx = clock.x - width / 2 - arc.center.x
                let dy = clock.y - 14 - arc.center.y
                check(clock.x + width / 2 <= side + 0.001 && clock.y + 14 <= side &&
                      hypot(dx, dy) > arc.radius, "Silk: remaining time fits outside the seek rail")
            }
            let slot = CGRect(x: 0, y: 0, width: side, height: side)
            check(arc.coverFrame.minX < 0 && arc.coverFrame.minY < 0 && slot.contains(arc.center),
                  "Silk: the record extends beyond the upper left corner")
            check(arc.discFrame.contains(arc.coverFrame) && arc.coverFrame.width > arc.discFrame.width * 0.90
                && arc.coverFrame.width < arc.discFrame.width * 0.91, "Silk: large motif with visible grooves")
            check(arc.point(0).x < arc.point(1).x && arc.point(0.5).y > arc.point(1).y &&
                  abs((arc.start - arc.end) * 180 / .pi - (wide ? 68 : 72)) < 0.001,
                  "Silk: short lower-right seek arc clears the tonearm")
            if wide { check(arc.point(0).x < side * 0.17, "Silk: shift the rail left in landscape") }
            let needleRadius = hypot(arc.stylus.x - arc.center.x, arc.stylus.y - arc.center.y)
            check(needleRadius > arc.coverFrame.width / 2 && needleRadius < arc.discFrame.width / 2 &&
                  hypot(arc.stylus.x - arc.point(1).x, arc.stylus.y - arc.point(1).y) > 22,
                  "Silk: stylus rests on the vinyl outside the scrubber touch target")
            for step in 0...100 {
                let fraction = Double(step) / 100
                let point = arc.point(fraction)
                let handle = SeekHandle(fraction: fraction, isCurved: true, landscape: wide)
                let hit = handle.target(in: slot)
                check(slot.contains(hit) && hit.width == 44 && hit.height == 44 && handle.accepts(point, in: slot),
                      "Silk: grip and full touch region fit above the time row")
                check(hypot(point.x - arc.center.x, point.y - arc.center.y) >= arc.discFrame.width / 2 + 11.999,
                      "Silk: the enlarged grip clears the grooves")
                for offset: CGFloat in [-20, 0, 20] {
                    check(abs(arc.fraction(at: arc.point(fraction, offset: offset)) - fraction) < 0.000001,
                          "Silk seek projection")
                }
            }
            for y: CGFloat in [-30, side / 2, side] {
                check(arc.fraction(at: CGPoint(x: -30, y: y)) == 0, "Silk before start")
            }
            check(arc.fraction(at: CGPoint(x: side + 30, y: 0)) == 1, "Silk after end")
            let end = arc.point(1)
            let near = arc.point(0.95)
            check(arc.fraction(at: CGPoint(x: 2 * end.x - near.x, y: 2 * end.y - near.y)) == 1,
                  "Silk: dragging past the end along the tangent stays at the end")
        }
    }
}
