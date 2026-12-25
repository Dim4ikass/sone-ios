import ImageIO
import UIKit

/// Pictures of radio stations. They come from the servers of the stations, in any size and shape, and are drawn on a
/// white square.
enum StationLogos {
    private static let side: CGFloat = 512
    private static let sizeLimit = 3 * 1024 * 1024

    /// Without the network. Not for the main thread, see `cached`.
    static func stored(_ station: RadioStation, _ size: CoverImageCache.Size) -> UIImage? {
        station.logo.flatMap { CoverImageCache.image($0, size) }
    }

    /// From memory alone.
    static func cached(_ station: RadioStation, _ size: CoverImageCache.Size) -> UIImage? {
        station.logo.flatMap { CoverImageCache.cached($0, size) }
    }

    /// Nil for a station without a picture, or with one that iOS cannot read.
    static func load(_ station: RadioStation, _ size: CoverImageCache.Size) async -> UIImage? {
        if let image = stored(station, size) { return image }
        guard let address = station.logo, let url = URL(string: address), url.scheme == "https",
              let data = try? await HTTP.data(URLRequest(url: url)), data.count < sizeLimit, !Task.isCancelled
        else { return nil }
        return await Task.detached(priority: .utility) {
            guard let square = square(data)?.pngData() else { return nil }
            let images = CoverImageCache.Size.allCases.map {
                ($0, CoverImageCache.save(square, for: address, $0, isLetterboxed: false))
            }
            return images.first { $0.0 == size }?.1
        }.value
    }

    private static func square(_ data: Data) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: side
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              picture.width > 0, picture.height > 0 else { return nil }
        let width = CGFloat(picture.width), height = CGFloat(picture.height)
        let isSquare = abs(width - height) < max(width, height) * 0.05
        // A square logo often has a background of its own, everything else gets some air.
        let scale = side * (isSquare ? 1 : 0.86) / max(width, height)
        let size = CGSize(width: width * scale, height: height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let canvas = CGSize(width: side, height: side)
        return UIGraphicsImageRenderer(size: canvas, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: canvas))
            UIImage(cgImage: picture).draw(in: CGRect(
                x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height
            ))
        }
    }
}
