import ImageIO
import UIKit

struct WallpaperPhoto: Equatable {
    /// Less contrast and another brightness for the whole photo. A gray veil on top would look dirty.
    struct Tone {
        let shift: Double

        /// - Parameter brightness: Average of the whole photo.
        init(brightness: Double, isDark: Bool) {
            shift = isDark ? -min(0.45, max(0, brightness - 0.18)) : min(0.45, max(0, 0.78 - brightness))
        }

        /// Use the same exposure for the original meadow and its thumbnail.
        /// Automatic brightening clips the clouds and turns pale blue sky white.
        init(of image: UIImage, wallpaper: Wallpaper, isDark: Bool) {
            if wallpaper == .aeroLive {
                shift = isDark ? -0.19 : 0.11
            } else {
                let average = ColorSampler.sample(image)?.brightness ?? 0.5
                shift = Tone(brightness: average, isDark: isDark).shift
            }
        }

        func apply(_ value: Double) -> Double { (value - 0.5) * Self.contrast + 0.5 + shift }

        static let contrast = 0.9
    }

    let id = UUID()
    let image: UIImage
    let accent: RGB?
    let brightness: Double

    static func == (left: WallpaperPhoto, right: WallpaperPhoto) -> Bool { left.id == right.id }

    /// Keeps text readable above the photo.
    func tone(isDark: Bool) -> Tone { Tone(brightness: brightness, isDark: isDark) }
}

/// Keeps the user's wallpaper in Application Support. Call it off the main thread.
enum WallpaperPhotoStore {
    private static let fileURL = URL.applicationSupportDirectory
        .appending(path: "Wallpaper", directoryHint: .isDirectory)
        .appending(path: "photo.jpg", directoryHint: .notDirectory)

    /// Ask UIKit once, before the background task. The image is never decoded at camera resolution.
    @MainActor static var screenLimit: Int {
        let edges = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen.nativeBounds }
        return max(1, Int(edges.map { max($0.width, $0.height) }.max() ?? 2800))
    }

    static func open(_ data: Data, limit: Int = 3200) throws -> UIImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: limit
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return UIImage(cgImage: image)
    }

    static func save(_ image: UIImage) throws -> WallpaperPhoto {
        guard let jpeg = image.jpegData(compressionQuality: 0.96) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try jpeg.write(to: fileURL, options: .atomic)
        return makePhoto(image)
    }

    static func load(limit: Int) -> WallpaperPhoto? {
        guard
            let data = try? Data(contentsOf: fileURL),
            let image = try? open(data, limit: limit)
        else { return nil }
        return makePhoto(image)
    }

    static func delete() { try? FileManager.default.removeItem(at: fileURL) }

    private static func makePhoto(_ image: UIImage) -> WallpaperPhoto {
        let sample = ColorSampler.sample(image)
        return WallpaperPhoto(image: image, accent: sample?.accent, brightness: sample?.brightness ?? 0.5)
    }
}
