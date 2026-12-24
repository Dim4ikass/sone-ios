import Foundation

/// Hue and chroma of shadow, midtone and highlight, taken from a cover. How bright each of them is, the
/// place decides where they are used.
struct CoverTones: Equatable {
    let shadow: LCH
    let midtone: LCH
    let highlight: LCH

    /// Cool silver for covers without a color of their own.
    static let graphite: CoverTones = {
        let tone = LCH(0.5, 0.012, 262 * LCH.degree)
        return CoverTones(shadow: tone, midtone: tone, highlight: tone)
    }()

    private init(shadow: LCH, midtone: LCH, highlight: LCH) {
        self.shadow = shadow
        self.midtone = midtone
        self.highlight = highlight
    }

    private static let binCount = 36
    /// Below this chroma a pixel counts as gray.
    private static let gray = 0.03

    private struct Cluster {
        var lightness = 0.0, chroma = 0.0, a = 0.0, b = 0.0, weight = 0.0
        var color: LCH { LCH(lightness / weight, chroma / weight, atan2(b, a)) }
    }

    /// Finds the hue that carries the picture and, if there is one, a second hue beside it.
    init(pixels: [RGB]) {
        var seen: [(color: LCH, weight: Double)] = []
        var bins = [Double](repeating: 0, count: Self.binCount)
        for pixel in pixels {
            let color = LCH(pixel)
            guard color.chroma >= Self.gray, color.lightness >= 0.1 else { continue }
            // A small vivid area says more about a cover than a large pale one.
            let weight = color.chroma - Self.gray * 0.6
            seen.append((color, weight))
            bins[Int((color.hue / (2 * .pi) + 1) * Double(Self.binCount)) % Self.binCount] += weight
        }
        let smooth = bins.indices.map { index in
            [1.0, 2, 3, 2, 1].enumerated().reduce(0) { sum, part in
                sum + part.element * bins[(index + part.offset - 2 + Self.binCount) % Self.binCount]
            }
        }
        func hue(_ index: Int) -> Double { Double(index) / Double(Self.binCount) * 2 * .pi }
        func cluster(_ index: Int) -> Cluster {
            let center = hue(index) + .pi / Double(Self.binCount)
            var sum = Cluster()
            for (color, weight) in seen where abs(LCH.turn(from: center, to: color.hue)) <= 24 * LCH.degree {
                sum.lightness += color.lightness * weight
                sum.chroma += color.chroma * weight
                sum.a += cos(color.hue) * weight
                sum.b += sin(color.hue) * weight
                sum.weight += weight
            }
            return sum
        }
        /// The first of the largest values.
        func peak(_ values: [Double]) -> Int { values.indices.reduce(0) { values[$1] > values[$0] ? $1 : $0 } }

        let total = Double(max(1, pixels.count))
        let top = peak(smooth)
        let carrier = cluster(top)
        guard Double(seen.count) / total > 0.05, carrier.weight / total >= 0.0016 else {
            self = Self.graphite
            return
        }
        let main = carrier.color

        let apart = smooth.indices.map { index in
            abs(LCH.turn(from: hue(top), to: hue(index))) > 36 * LCH.degree ? smooth[index] : 0
        }
        let other = peak(apart)
        let neighbor = apart[other] > 0.16 * smooth[top] ? cluster(other) : Cluster()
        let second = neighbor.weight > 0 ? neighbor.color : nil

        // A dark color holds less chroma than a bright one of the same strength.
        let chroma = (main.chroma * 1.3 * (0.5 / main.lightness).clamped(to: 1...1.5)).clamped(to: 0.045...0.2)
        func moved(to target: Double, by limit: Double) -> Double {
            let limit = limit * LCH.degree
            return main.hue + LCH.turn(from: main.hue, to: target).clamped(to: -limit...limit)
        }
        // The three tones stay close together, so the way from one to the next never leads through mud.
        let beside = second.map { moved(to: $0.hue, by: 62) }
        let isBelow = second.map { $0.lightness < main.lightness } ?? false
        // Alone, a color leans a little to blue in its shadow and to yellow in its light, as real light does.
        let shadowHue = isBelow ? beside : nil
        let highlightHue = isBelow ? nil : beside
        self.init(
            shadow: LCH(main.lightness, chroma, shadowHue ?? moved(to: 264 * LCH.degree, by: 10)),
            midtone: LCH(main.lightness, chroma, main.hue),
            highlight: LCH(main.lightness, chroma, highlightHue ?? moved(to: 90 * LCH.degree, by: 10))
        )
    }
}

/// Every brightness of a wallpaper gets one color between the shadow and the highlight of a cover.
struct ToneCurve {
    private struct Profile {
        let lightness: [Double], chroma: [Double], limit: [Double]
        /// Where the median of the picture should end up.
        let middle: Double
    }

    private static let dark = Profile(
        lightness: [0.13, 0.4, 0.69], chroma: [0.62, 1, 0.72], limit: [0.09, 0.175, 0.13], middle: 0.36
    )
    private static let light = Profile(
        lightness: [0.72, 0.87, 0.985], chroma: [0.7, 0.55, 0.12], limit: [0.12, 0.085, 0.014], middle: 0.5
    )

    let middle: Double
    private let stops: [LCH]

    init(_ tones: CoverTones, isDark: Bool) {
        let profile = isDark ? Self.dark : Self.light
        middle = profile.middle
        stops = [tones.shadow, tones.midtone, tones.highlight].enumerated().map { index, tone in
            let lightness = profile.lightness[index]
            return LCH(lightness, min(tone.chroma * profile.chroma[index], profile.limit[index]),
                       Self.golden(tone.hue, lightness: lightness))
        }
    }

    /// - Parameter place: 0 is the shadow, 1 the highlight.
    func color(at place: Double) -> LCH {
        func curve(_ a: Double, _ b: Double, _ c: Double) -> Double {
            2 * a * (place - 0.5) * (place - 1) - 4 * b * place * (place - 1) + 2 * c * place * (place - 0.5)
        }
        let (shadow, midtone, highlight) = (stops[0], stops[1], stops[2])
        // Flat around the midtone: the eye sees a corner in the hue as a line in a soft gradient.
        let away = abs(2 * place - 1)
        let target = place < 0.5 ? shadow.hue : highlight.hue
        return LCH(
            curve(shadow.lightness, midtone.lightness, highlight.lightness),
            max(0, curve(shadow.chroma, midtone.chroma, highlight.chroma)),
            midtone.hue + LCH.turn(from: midtone.hue, to: target) * away * away * (2 - away)
        )
    }

    /// For a wallpaper without a picture: the tone that covers most of a recolored one.
    var evenColor: RGB { color(at: middle).rgb }

    /// Dark yellow looks like olive mud, so it leans towards amber.
    private static func golden(_ hue: Double, lightness: Double) -> Double {
        let off = LCH.turn(from: 92 * LCH.degree, to: hue) / (40 * LCH.degree)
        guard abs(off) < 1, lightness < 0.62 else { return hue }
        return hue - 12 * LCH.degree * (1 + cos(off * .pi))
    }
}

/// Paints a picture in the colors of a cover. Its own color is dropped first: only the brightness is left,
/// stretched to the full range. So the two never mix, and folds and light stay where they were.
enum Recolor {
    private static let steps = 2048

    /// - Parameter pixels: RGBA, eight bits each. Changed in place.
    static func apply(_ curve: ToneCurve, to pixels: UnsafeMutableBufferPointer<UInt8>) {
        let count = pixels.count / 4
        guard count > 0 else { return }

        // A few thousand pixels tell enough about the brightness.
        var sample: [Float] = []
        for index in stride(from: 0, to: count, by: max(1, count / 5000)) { sample.append(luma(pixels, index * 4)) }
        sample.sort()
        func level(_ part: Double) -> Double { Double(sample[Int(part * Double(sample.count - 1))]) }
        let low = level(0.005)
        // A flat photo is stretched five times at most. Beyond that the blocks of its JPEG come out.
        let range = max(0.2, level(0.997) - low)
        let median = ((level(0.5) - low) / range).clamped(to: 0.02...0.98)
        // Lifts or lowers the middle on the way.
        let bend = (median * (1 - curve.middle) / (curve.middle * (1 - median))).clamped(to: 0.15...3)

        var table = [SIMD3<Float>](repeating: .zero, count: steps)
        for step in 0..<steps {
            let place = Double(step) / Double(steps - 1)
            let color = curve.color(at: place / (place + bend * (1 - place))).rgb
            table[step] = SIMD3(Float(color.red), Float(color.green), Float(color.blue)) * 255
        }

        let scale = Float(1 / range), offset = Float(low), last = Float(steps - 1)
        var noise: UInt32 = 0x9E37_79B9
        table.withUnsafeBufferPointer { table in
            for index in 0..<count {
                let place = index * 4
                let level = min(1, max(0, (luma(pixels, place) - offset) * scale))
                let color = table[Int(level * last)]
                // Rounding by chance hides the steps between two neighboring shades.
                noise ^= noise << 13
                noise ^= noise >> 17
                noise ^= noise << 5
                let chance = Float(noise & 0xFFFF) / 65_536
                pixels[place] = UInt8(min(255, color.x + chance))
                pixels[place + 1] = UInt8(min(255, color.y + chance))
                pixels[place + 2] = UInt8(min(255, color.z + chance))
            }
        }
    }

    private static func luma(_ pixels: UnsafeMutableBufferPointer<UInt8>, _ place: Int) -> Float {
        (0.2126 * Float(pixels[place]) + 0.7152 * Float(pixels[place + 1]) + 0.0722 * Float(pixels[place + 2])) / 255
    }
}
