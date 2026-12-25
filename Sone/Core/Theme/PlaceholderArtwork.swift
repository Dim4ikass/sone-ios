import UIKit

/// Draws a cover for tracks without artwork. The color depends on the track, so a track looks
/// the same in the app and on the lock screen.
@MainActor
enum PlaceholderArtwork {
    private static let side: CGFloat = 600
    /// One picture per symbol and palette, not per track.
    private static var cache: [String: UIImage] = [:]

    /// Light and dark tone of each cover.
    private static let palettes: [(light: RGB, dark: RGB)] = [
        (RGB(0x55616F), RGB(0x1D222A)),
        (RGB(0x3B7482), RGB(0x0F2830)),
        (RGB(0x9A6D45), RGB(0x2E1D12)),
        (RGB(0x567A5D), RGB(0x17261B)),
        (RGB(0x8A5457), RGB(0x2B1719)),
        (RGB(0x7D7257), RGB(0x25211A))
    ]

    static func clear() { cache = [:] }

    /// The track's own artwork if it is in memory, or a drawn one. Views and the lock screen ask on the main thread, and
    /// `AppContainer.show` tells the lock screen when the cover has arrived.
    static func image(for track: Track?) -> UIImage {
        track?.cachedArtwork(.full) ?? image(seed: track?.id ?? "", symbolName: "music.note")
    }

    /// For a station without a logo.
    static func image(for station: RadioStation) -> UIImage {
        image(seed: station.id, symbolName: "antenna.radiowaves.left.and.right")
    }

    private static func image(seed: String, symbolName: String) -> UIImage {
        let index = checksum(of: seed) % palettes.count
        let key = "\(symbolName) \(index)"
        if let cached = cache[key] { return cached }

        let image = draw(palettes[index], symbolName: symbolName)
        cache[key] = image
        return image
    }

    /// `String.hashValue` changes with every launch, this value does not.
    private static func checksum(of text: String) -> Int {
        text.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xFFFFFF }
    }

    private static func draw(_ palette: (light: RGB, dark: RGB), symbolName: String) -> UIImage {
        let size = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let colors = [uiColor(palette.light).cgColor, uiColor(palette.dark).cgColor] as CFArray
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0, 1]
            ) {
                context.cgContext.drawRadialGradient(
                    gradient,
                    startCenter: CGPoint(x: side * 0.25, y: side * 0.15),
                    startRadius: 0,
                    endCenter: CGPoint(x: side * 0.4, y: side * 0.4),
                    endRadius: side * 0.95,
                    options: .drawsAfterEndLocation
                )
            }

            let configuration = UIImage.SymbolConfiguration(pointSize: side * 0.28, weight: .medium)
            guard let symbol = UIImage(systemName: symbolName, withConfiguration: configuration)?
                .withTintColor(UIColor(white: 1, alpha: 0.82), renderingMode: .alwaysOriginal)
            else { return }
            symbol.draw(at: CGPoint(
                x: (side - symbol.size.width) / 2,
                y: (side - symbol.size.height) / 2
            ))
        }
    }

    private static func uiColor(_ color: RGB) -> UIColor {
        UIColor(red: color.red, green: color.green, blue: color.blue, alpha: 1)
    }
}
