import Foundation

func testPlayerPhases() {
    testSilkVinyl()
    testSeekHandle()
    for height: CGFloat in [568, 667, 844, 874, 932] {
        check(PlayerSpacing.neonTitle(height: height) == height * 0.56, "Neon title below midpoint")
    }
    for design in AppDesignStyle.allCases {
        check(PlayerSpacing.extra(height: 620, header: 100, cover: 355, design: design) == 0, "compact player: \(design)")
        check(PlayerSpacing.extra(height: 950, header: 110, cover: 380, design: design) == 56, "tall player: \(design)")
    }
    testMixLook()
    testArtistPhase()
    testFadeCurves()
    testCoverSwipe()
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

private func testSeekHandle() {
    let rail = CGRect(x: 0, y: 0, width: 320, height: 32)
    let handle = SeekHandle(fraction: 0.75, isCurved: false)
    let hit = handle.target(in: rail)
    check(hit.contains(CGPoint(x: 240, y: 16)) && !hit.contains(CGPoint(x: 160, y: 16)), "seek only at playhead")
    check(handle.position(CGSize(width: 6, height: 15), width: 320) == 0.75, "vertical motion does not seek")
    check(handle.position(CGSize(width: 3, height: 0), width: 320) == 0.75, "tap jitter does not seek")
    check(handle.position(CGSize(width: -80, height: 0), width: 320) == 0.5, "seek backwards from pickup")
    check(handle.position(CGSize(width: 140, height: 0), width: 320) == 1, "seek clamps to end")
    check(handle.position(CGSize(width: -280, height: 0), width: 320) == 0, "seek clamps to start")

    let silk = SeekHandle(fraction: 0.25, isCurved: true)
    let square = CGRect(x: 0, y: 0, width: 320, height: 320)
    let start = SilkVinylGeometry.point(at: 0.25, side: 320)
    let end = SilkVinylGeometry.point(at: 0.65, side: 320)
    let shift = CGSize(width: end.x - start.x, height: end.y - start.y)
    check(silk.target(in: square).contains(start) && !silk.target(in: square).contains(end), "Silk playhead hit area")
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
    check(!ArtistScroll.passesName(0, height: 400), "artist: the name stands on the portrait at rest")
    check(ArtistScroll.passesName(400, height: 400), "artist: the bar shows the name after the portrait")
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
    for side: CGFloat in [200, 270, 390, 430, 560] {
        let center = SilkVinylGeometry.center(side: side)
        let disc = SilkVinylGeometry.discFrame(side: side)
        let inset = SilkVinylGeometry.railInset
        check(disc.minX < 0 && disc.minY < 0, "vinyl: record leaves the slot at the left and top")
        check(disc.maxX < side && disc.maxY < side, "vinyl: lower right arc stays in the slot")
        check(center.x < side / 2 && center.x > 0, "vinyl: center lies towards the upper left")

        let start = SilkVinylGeometry.point(at: 0, side: side)
        let end = SilkVinylGeometry.point(at: 1, side: side)
        check(abs(start.x - inset) < 0.01 && abs(end.y - inset) < 0.01, "vinyl: rail ends keep the inset")
        check(start.y > center.y && end.x > center.x, "vinyl: rail runs from lower left to upper right")

        for step in 0...20 {
            let fraction = Double(step) / 20
            let point = SilkVinylGeometry.point(at: fraction, side: side)
            check(point.x >= 0 && point.x <= side && point.y >= 0 && point.y <= side, "vinyl: rail in the slot")
            check(abs(SilkVinylGeometry.fraction(at: point, side: side) - fraction) < 0.000_001,
                  "vinyl: finger on the rail round trip")
            // A finger beside the rail, on the same ray, means the same place.
            let beside = SilkVinylGeometry.point(at: fraction, side: side,
                                                 radius: SilkVinylGeometry.railRadius(side: side) - 20)
            check(abs(SilkVinylGeometry.fraction(at: beside, side: side) - fraction) < 0.000_001,
                  "vinyl: radial offset is ignored")
        }

        check(SilkVinylGeometry.fraction(at: CGPoint(x: -30, y: side), side: side) == 0,
              "vinyl: beyond the start stays at 0")
        check(SilkVinylGeometry.fraction(at: CGPoint(x: side, y: -30), side: side) == 1,
              "vinyl: beyond the end stays at 1")

        let far = SilkVinylGeometry.fadeLocation(slotY: -side * 0.42, side: side)
        let middle = SilkVinylGeometry.fadeLocation(slotY: -side * 0.2, side: side)
        let near = SilkVinylGeometry.fadeLocation(slotY: side * 0.04, side: side)
        check(far >= 0 && far < middle && middle < near && near < 1, "vinyl: fade stops in order")
    }
}
