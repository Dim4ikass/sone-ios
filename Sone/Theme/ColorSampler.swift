import UIKit

/// Finds the dominant colors of a picture and its brightness.
enum ColorSampler {
    struct Result: Equatable {
        /// Nil for gray pictures, the interface then stays neutral.
        let accent: RGB?
        /// Average brightness from 0 to 1.
        let brightness: Double
        let palette: CoverPalette
        /// For the adaptive wallpaper.
        let tones: CoverTones
    }

    private static let side = 32
    private static let hueBuckets = 12

    static func sample(_ image: UIImage) -> Result? {
        guard let pixels = pixels(of: image) else { return nil }
        let tones = CoverTones(pixels: pixels)

        var weights = [Double](repeating: 0, count: hueBuckets)
        var sums = [RGB](repeating: .black, count: hueBuckets)
        var brightness = 0.0
        var average = RGB.black

        for pixel in pixels {
            average.red += pixel.red
            average.green += pixel.green
            average.blue += pixel.blue
            brightness += 0.299 * pixel.red + 0.587 * pixel.green + 0.114 * pixel.blue
            let high = max(pixel.red, pixel.green, pixel.blue)
            let chroma = high - min(pixel.red, pixel.green, pixel.blue)
            guard chroma > 0.08 else { continue }

            let bucket = min(hueBuckets - 1, Int(hue(of: pixel, high: high, chroma: chroma) * Double(hueBuckets)))
            let weight = chroma * high
            weights[bucket] += weight
            sums[bucket].red += pixel.red * weight
            sums[bucket].green += pixel.green * weight
            sums[bucket].blue += pixel.blue * weight
        }

        let count = Double(pixels.count)
        brightness /= count
        average = average.divided(by: count)
        guard
            let best = weights.indices.max(by: { weights[$0] < weights[$1] }),
            weights[best] > count * 0.01
        else {
            let palette = CoverPalette(main: average, second: average, average: average)
            return Result(accent: nil, brightness: brightness, palette: palette, tones: tones)
        }

        let accent = sums[best].divided(by: weights[best])
        // Neighbors on the color wheel are shades of the same color.
        let others = weights.indices.filter { index in
            let distance = abs(index - best)
            return min(distance, hueBuckets - distance) >= 2 && weights[index] > weights[best] * 0.12
        }
        let other = others.max { weights[$0] < weights[$1] }
        let palette = CoverPalette(
            main: accent,
            second: other.map { sums[$0].divided(by: weights[$0]) } ?? accent,
            average: average
        )
        return Result(accent: accent, brightness: brightness, palette: palette, tones: tones)
    }

    /// Hue from 0 to 1.
    private static func hue(of pixel: RGB, high: Double, chroma: Double) -> Double {
        let sector: Double
        if high == pixel.red {
            sector = (pixel.green - pixel.blue) / chroma
        } else if high == pixel.green {
            sector = (pixel.blue - pixel.red) / chroma + 2
        } else {
            sector = (pixel.red - pixel.green) / chroma + 4
        }
        return (sector < 0 ? sector + 6 : sector) / 6
    }

    private static func pixels(of image: UIImage) -> [RGB]? {
        guard let cgImage = image.cgImage else { return nil }
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let isDrawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard isDrawn else { return nil }

        var pixels: [RGB] = []
        pixels.reserveCapacity(side * side)
        for offset in stride(from: 0, to: bytes.count, by: 4) {
            let red = Double(bytes[offset]) / 255
            let green = Double(bytes[offset + 1]) / 255
            let blue = Double(bytes[offset + 2]) / 255
            pixels.append(RGB(red: red, green: green, blue: blue))
        }
        return pixels
    }
}

private extension RGB {
    /// Turns a sum of colors into their average.
    func divided(by weight: Double) -> RGB {
        RGB(red: red / weight, green: green / weight, blue: blue / weight)
    }
}
