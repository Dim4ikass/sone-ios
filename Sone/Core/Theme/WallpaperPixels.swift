import Foundation

/// One channel of a picture in 16 bits, so that no color steps appear while it is softened and stretched.
struct PixelPlane {
    let width: Int
    let height: Int
    var values: [UInt16]

    /// Gauss, first along the rows and then along the columns. `spread` is the standard deviation in pixels.
    mutating func soften(spread: Double) {
        guard spread > 0.2, width > 1, height > 1 else { return }
        if spread > Self.widestBell {
            for radius in Self.meanRadii(spread: spread) {
                averageRows(radius)
                averageColumns(radius)
            }
            return
        }
        let weights = Self.weights(spread: spread)
        softenRows(weights)
        softenColumns(weights)
    }

    /// A wider bell would take a hundred steps for every pixel. Three running means after each other come so close to
    /// it that nobody sees a difference, and take the same time for every width.
    private static let widestBell = 5.0

    /// Three means with the same standard deviation as the bell.
    private static func meanRadii(spread: Double) -> [Int] {
        let width = (4 * spread * spread + 1).squareRoot()
        let small = max(0, (Int(width) - 1) / 2)
        let side = Double(2 * small + 1)
        let rest = 12 * spread * spread - 3 * side * side - 12 * side - 9
        let smallCount = Int((rest / (-4 * side - 4)).rounded())
        return (0..<3).map { $0 < smallCount ? small : small + 1 }
    }

    /// Half of the bell, beginning in the middle. Both halves together are 65536.
    private static func weights(spread: Double) -> [UInt32] {
        let radius = max(1, Int((spread * 3).rounded(.up)))
        let bell = (0...radius).map { exp(-Double($0 * $0) / (2 * spread * spread)) }
        let sum = bell[0] + 2 * bell.dropFirst().reduce(0, +)
        var weights = bell.map { UInt32(($0 / sum * 65536).rounded(.down)) }
        weights[0] = 65536 - 2 * weights.dropFirst().reduce(0, +)
        return weights
    }

    private mutating func softenRows(_ weights: [UInt32]) {
        let (width, height, radius) = (width, height, weights.count - 1)
        // The row with its first and last value repeated beyond both ends.
        var line = [UInt16](repeating: 0, count: width + 2 * radius)
        values.withUnsafeMutableBufferPointer { values in
            line.withUnsafeMutableBufferPointer { line in
                weights.withUnsafeBufferPointer { weights in
                    for y in 0..<height {
                        let start = y * width
                        for x in 0..<radius {
                            line[x] = values[start]
                            line[radius + width + x] = values[start + width - 1]
                        }
                        for x in 0..<width { line[radius + x] = values[start + x] }
                        for x in 0..<width {
                            var sum = UInt32(line[radius + x]) &* weights[0]
                            for step in 1...radius {
                                let pair = UInt32(line[radius &+ x &- step]) &+ UInt32(line[radius &+ x &+ step])
                                sum = sum &+ pair &* weights[step]
                            }
                            values[start + x] = UInt16(truncatingIfNeeded: sum >> 16)
                        }
                    }
                }
            }
        }
    }

    /// Adds up whole rows, which is much faster than going down column by column.
    private mutating func softenColumns(_ weights: [UInt32]) {
        let (width, height, radius) = (width, height, weights.count - 1)
        let source = values
        var sums = [UInt32](repeating: 0, count: width)
        source.withUnsafeBufferPointer { source in
            values.withUnsafeMutableBufferPointer { values in
                sums.withUnsafeMutableBufferPointer { sums in
                    for y in 0..<height {
                        let middle = y * width
                        for x in 0..<width { sums[x] = UInt32(source[middle + x]) &* weights[0] }
                        for step in 1...radius {
                            let (above, below) = (max(0, y - step) * width, min(height - 1, y + step) * width)
                            let weight = weights[step]
                            for x in 0..<width {
                                let pair = UInt32(source[above &+ x]) &+ UInt32(source[below &+ x])
                                sums[x] = sums[x] &+ pair &* weight
                            }
                        }
                        for x in 0..<width { values[middle + x] = UInt16(truncatingIfNeeded: sums[x] >> 16) }
                    }
                }
            }
        }
    }
}

private extension PixelPlane {
    /// The first and the last value are repeated beyond both ends.
    mutating func averageRows(_ radius: Int) {
        let (width, height, count) = (width, height, UInt32(2 * radius + 1))
        var line = [UInt16](repeating: 0, count: width)
        values.withUnsafeMutableBufferPointer { values in
            line.withUnsafeMutableBufferPointer { line in
                for y in 0..<height {
                    let start = y * width
                    for x in 0..<width { line[x] = values[start + x] }
                    var sum = UInt32(line[0]) * UInt32(radius + 1)
                    for step in 1...max(1, radius) where step <= radius { sum += UInt32(line[min(width - 1, step)]) }
                    for x in 0..<width {
                        values[start + x] = UInt16(truncatingIfNeeded: (sum &+ count / 2) / count)
                        sum = sum &+ UInt32(line[min(width - 1, x + radius + 1)]) &- UInt32(line[max(0, x - radius)])
                    }
                }
            }
        }
    }

    mutating func averageColumns(_ radius: Int) {
        let (width, height, count) = (width, height, UInt32(2 * radius + 1))
        let source = values
        var sums = [UInt32](repeating: 0, count: width)
        source.withUnsafeBufferPointer { source in
            values.withUnsafeMutableBufferPointer { values in
                sums.withUnsafeMutableBufferPointer { sums in
                    for step in -radius...radius {
                        let row = min(height - 1, max(0, step)) * width
                        for x in 0..<width { sums[x] = sums[x] &+ UInt32(source[row + x]) }
                    }
                    for y in 0..<height {
                        let (row, next) = (y * width, min(height - 1, y + radius + 1) * width)
                        let last = max(0, y - radius) * width
                        for x in 0..<width {
                            values[row + x] = UInt16(truncatingIfNeeded: (sums[x] &+ count / 2) / count)
                            sums[x] = sums[x] &+ UInt32(source[next + x]) &- UInt32(source[last + x])
                        }
                    }
                }
            }
        }
    }
}

/// How dark and how bright a picture is. The colors of a cover are spread over exactly this range.
struct BrightnessLevels {
    let low: Double
    let high: Double
    let median: Double

    /// - Parameter pixels: RGBA of a small copy of the picture.
    init(pixels: [UInt8]) {
        let luma = stride(from: 0, to: pixels.count - 3, by: 4).map { offset in
            0.2126 * Double(pixels[offset]) + 0.7152 * Double(pixels[offset + 1]) + 0.0722 * Double(pixels[offset + 2])
        }.sorted()
        func value(_ part: Double) -> Double {
            luma.isEmpty ? 0 : luma[min(luma.count - 1, Int(part * Double(luma.count)))] / 255
        }
        // The few brightest and darkest pixels say nothing about the picture.
        low = value(0.005)
        high = value(0.997)
        median = value(0.5)
    }
}

/// Translates the brightness of a picture into the colors of a cover, the same way as the Windows version.
struct ToneTable {
    static let count = 4096
    /// Red, green and blue in 16 bits, one after another.
    let values: [UInt16]

    /// Place on the tone curve for the middle brightness of the picture. Text has to stay readable above it.
    static func middle(isDark: Bool) -> Double { isDark ? 0.36 : 0.5 }

    // Mix in the preset's pigment when building the small LUT, never in the per-pixel loop.
    private static func pigment(_ wallpaper: Wallpaper?, isDark: Bool) -> (RGB, RGB)? {
        let range: (UInt32, UInt32)
        switch wallpaper {
        case .standard: range = isDark ? (0x071325, 0x53769C) : (0xAECAF0, 0xECF8FF)
        case .glassLive: range = isDark ? (0x0D1523, 0x515E72) : (0xC0CCD6, 0xFFFCF6)
        case .scrapbookPaper: range = isDark ? (0x17152C, 0x995244) : (0xD18D74, 0xFFEFD2)
        case .scrapbookLive: range = isDark ? (0x061D13, 0x467248) : (0xB7D3AE, 0xF6F5D6)
        case .silkIce: range = isDark ? (0x210818, 0xB44464) : (0xE399AA, 0xFFF0DE)
        case .silkLive: range = isDark ? (0x1B0E11, 0xAC6741) : (0xDB9F80, 0xFFEED9)
        default: return nil
        }
        return (RGB(range.0), RGB(range.1))
    }

    init(_ curve: ToneCurve, levels: BrightnessLevels, isDark: Bool, wallpaper: Wallpaper? = nil) {
        let gain = 1 / max(0.2, levels.high - levels.low)
        let median = ((levels.median - levels.low) * gain).clamped(to: 0.02...0.98)
        let middle = Self.middle(isDark: isDark)
        // Bends the curve so that the middle brightness ends up at `middle`.
        let bend = (median * (1 - middle) / (middle * (1 - median))).clamped(to: 0.15...3)
        let pigment = Self.pigment(wallpaper, isDark: isDark)
        let colors = (0...256).map { index -> RGB in
            let t = Double(index) / 256
            let sampled = curve.color(at: t).rgb
            guard let (low, high) = pigment else { return sampled }
            return low.mixed(with: high, amount: t).mixed(with: sampled, amount: 0.32)
        }

        var values: [UInt16] = []
        values.reserveCapacity(Self.count * 3)
        for index in 0..<Self.count {
            let x = ((Double(index) / Double(Self.count - 1) - levels.low) * gain).clamped(to: 0...1)
            let place = x / (x + bend * (1 - x)) * 256
            let step = min(255, Int(place))
            let color = colors[step].mixed(with: colors[step + 1], amount: place - Double(step))
            for part in [color.red, color.green, color.blue] {
                values.append(UInt16((part.clamped(to: 0...1) * 65535).rounded()))
            }
        }
        self.values = values
    }
}

/// Uniform round-to-nearest from a 16-bit channel. No patterned thresholds in the finished image.
@inline(__always)
func wallpaperByte(_ value: UInt16) -> UInt8 {
    UInt8((UInt32(value) + 128) / 257)
}
