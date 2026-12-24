import UIKit

struct WallpaperPhoto: Equatable {
    let image: UIImage
    let accent: RGB?
    let brightness: Double
}

/// Keeps the user's wallpaper in Application Support. Call it off the main thread.
enum WallpaperPhotoStore {
    private static let fileURL = URL.applicationSupportDirectory
        .appending(path: "Wallpaper", directoryHint: .isDirectory)
        .appending(path: "photo.jpg", directoryHint: .notDirectory)

    /// Enough for the largest iPhone screen.
    private static let longSide: CGFloat = 2900

    static func save(_ data: Data) throws -> WallpaperPhoto {
        guard
            let image = UIImage(data: data)?.downscaled(toLongSide: longSide),
            let jpeg = image.jpegData(compressionQuality: 0.92)
        else { throw CocoaError(.fileReadCorruptFile) }

        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try jpeg.write(to: fileURL, options: .atomic)
        return makePhoto(image)
    }

    static func load() -> WallpaperPhoto? {
        guard
            let data = try? Data(contentsOf: fileURL),
            let image = UIImage(data: data)?.downscaled(toLongSide: longSide)
        else { return nil }
        return makePhoto(image)
    }

    static func delete() { try? FileManager.default.removeItem(at: fileURL) }

    private static func makePhoto(_ image: UIImage) -> WallpaperPhoto {
        let sample = ColorSampler.sample(image)
        return WallpaperPhoto(image: image, accent: sample?.accent, brightness: sample?.brightness ?? 0.5)
    }
}
