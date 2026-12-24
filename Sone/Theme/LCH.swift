import Foundation

/// A color in OKLCH: lightness 0...1, chroma, hue in radians. Colors are picked and toned here, because equal
/// numbers look equally bright. The math is the same as in the Windows version.
struct LCH: Equatable {
    var lightness: Double
    var chroma: Double
    var hue: Double

    static let degree = Double.pi / 180

    init(_ lightness: Double, _ chroma: Double, _ hue: Double) {
        self.lightness = lightness
        self.chroma = chroma
        self.hue = hue
    }

    init(_ color: RGB) {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let (red, green, blue) = (linear(color.red), linear(color.green), linear(color.blue))
        let l = cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
        let m = cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
        let s = cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)
        let a = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s
        let b = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s
        lightness = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s
        chroma = hypot(a, b)
        hue = atan2(b, a)
    }

    /// Chroma is taken away until the screen can show the color. Hue and lightness stay, so nothing turns muddy.
    var rgb: RGB {
        func gamma(_ value: Double) -> Double {
            let value = value.clamped(to: 0...1)
            return value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
        }
        let color = fitted.linear
        return RGB(red: gamma(color.red), green: gamma(color.green), blue: gamma(color.blue))
    }

    /// Shortest way to another hue, from -π to π.
    static func turn(from: Double, to: Double) -> Double { atan2(sin(to - from), cos(to - from)) }

    private var fitted: LCH {
        guard !isVisible else { return self }
        var (low, high) = (0.0, chroma)
        for _ in 0..<9 {
            let middle = (low + high) / 2
            if LCH(lightness, middle, hue).isVisible { low = middle } else { high = middle }
        }
        return LCH(lightness, low, hue)
    }

    private var isVisible: Bool {
        let edge = 0.0005
        let color = linear
        return [color.red, color.green, color.blue].allSatisfy { $0 >= -edge && $0 <= 1 + edge }
    }

    /// Linear sRGB. Values outside of 0...1 cannot be shown.
    private var linear: RGB {
        let (a, b) = (chroma * cos(hue), chroma * sin(hue))
        let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lightness - 0.0894841775 * a - 1.291485548 * b, 3)
        return RGB(
            red: 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            green: -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            blue: -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s
        )
    }
}
