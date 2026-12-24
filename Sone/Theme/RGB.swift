import SwiftUI

/// Plain sRGB color for contrast math, which SwiftUI's `Color` does not offer.
struct RGB: Hashable {
    var red: Double
    var green: Double
    var blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(_ hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    static let white = RGB(0xFFFFFF)
    static let black = RGB(0x000000)

    var color: Color { Color(red: red, green: green, blue: blue) }

    /// Relative luminance as defined by WCAG.
    var luminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    func contrast(with other: RGB) -> Double {
        let lighter = max(luminance, other.luminance)
        let darker = min(luminance, other.luminance)
        return (lighter + 0.05) / (darker + 0.05)
    }

    func mixed(with other: RGB, amount: Double) -> RGB {
        RGB(
            red: red + (other.red - red) * amount,
            green: green + (other.green - green) * amount,
            blue: blue + (other.blue - blue) * amount
        )
    }

    /// Same hue, moved towards white or black until its luminance lies in `range`.
    func toned(to range: ClosedRange<Double>) -> RGB {
        guard !range.contains(luminance) else { return self }
        let target: RGB = luminance > range.upperBound ? .black : .white
        // Luminance changes steadily on the way, so the place can be found by halving.
        var low = 0.0
        var high = 1.0
        var result = self
        for _ in 0..<24 {
            let middle = (low + high) / 2
            result = mixed(with: target, amount: middle)
            if range.contains(result.luminance) { return result }
            let isTooFar = target == .black
                ? result.luminance < range.lowerBound
                : result.luminance > range.upperBound
            if isTooFar { high = middle } else { low = middle }
        }
        return result
    }

    /// Same hue, moved towards white or black until it reads well on `background`.
    func readable(on background: RGB, ratio: Double = 4.5) -> RGB {
        let target: RGB = background.luminance < 0.5 ? .white : .black
        for step in 0...20 {
            let candidate = mixed(with: target, amount: Double(step) / 20)
            if candidate.contrast(with: background) >= ratio { return candidate }
        }
        return target
    }
}
