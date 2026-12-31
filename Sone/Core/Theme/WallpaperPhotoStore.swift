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

/// Keep Studio's choice independent even for users who previously shared a photo.
struct StudioWallpaper {
    static let key = "ui.studio.photo"
    static func enabled(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: key) as? Bool
            ?? (defaults.bool(forKey: "ui.studio.wallpaper") && defaults.string(forKey: "settings.wallpaper") == "photo")
    }

    var photo: WallpaperPhoto?
    var crop = WallpaperCrop()
    var wallpaperBlurred = false

    init(defaults: UserDefaults) {
        let legacy = Self.enabled(in: defaults)
        if let data = defaults.data(forKey: Self.key + ".crop") ?? (legacy ? defaults.data(forKey: "settings.wallpaperCrop") : nil) {
            crop = (try? JSONDecoder().decode(WallpaperCrop.self, from: data)) ?? WallpaperCrop()
        }
        wallpaperBlurred = defaults.object(forKey: Self.key + ".blurred") as? Bool
            ?? (legacy && defaults.bool(forKey: "settings.wallpaperBlurred"))
    }

    func persist(in defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(crop), forKey: Self.key + ".crop")
        defaults.set(wallpaperBlurred, forKey: Self.key + ".blurred")
    }

    mutating func clear() {
        photo = nil
        crop = WallpaperCrop()
    }

    static func migrateSharedPhoto(in defaults: UserDefaults) -> Bool {
        let showsPhoto = enabled(in: defaults)
        // Freeze the old choice before a subsequent classic wallpaper change can affect it.
        if defaults.object(forKey: key) == nil, defaults.object(forKey: "ui.studio.wallpaper") != nil {
            defaults.set(showsPhoto, forKey: key)
        }
        return showsPhoto && defaults.data(forKey: key + ".crop") == nil
    }
}

/// One writer for both app-private copies. The Photos originals are never touched.
actor WallpaperPhotoStore {
    static let shared = WallpaperPhotoStore()
    private let directory: URL

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "Wallpaper", directoryHint: .isDirectory)) {
        self.directory = directory
    }

    func fileURL(studio: Bool) -> URL {
        directory.appending(path: studio ? "studio.jpg" : "photo.jpg", directoryHint: .notDirectory)
    }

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

    func save(_ image: UIImage, studio: Bool) throws -> WallpaperPhoto {
        let fileURL = fileURL(studio: studio)
        guard let jpeg = image.jpegData(compressionQuality: 0.96) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try jpeg.write(to: fileURL, options: .atomic)
        return Self.makePhoto(image)
    }

    /// Migrate the private JPEG once without recompression or overwriting a later Studio choice.
    func migrateStudioCopy() throws {
        let original = fileURL(studio: false)
        let target = fileURL(studio: true)
        guard !FileManager.default.fileExists(atPath: target.path),
              FileManager.default.fileExists(atPath: original.path) else { return }
        try Data(contentsOf: original).write(to: target, options: .atomic)
    }

    @MainActor static func restore(in defaults: UserDefaults) async -> (WallpaperPhoto?, WallpaperPhoto?) {
        let limit = screenLimit
        let migrate = StudioWallpaper.migrateSharedPhoto(in: defaults)
        if migrate { try? await shared.migrateStudioCopy() }
        let classic = await shared.load(limit: limit, studio: false)
        guard StudioWallpaper.enabled(in: defaults) else { return (classic, nil) }
        let studio = await shared.load(limit: limit, studio: true)
        if migrate && classic == nil && studio == nil { defaults.set(false, forKey: StudioWallpaper.key) }
        return (classic, studio)
    }

    private func load(limit: Int, studio: Bool) -> WallpaperPhoto? {
        let fileURL = fileURL(studio: studio)
        guard
            let data = try? Data(contentsOf: fileURL),
            let image = try? Self.open(data, limit: limit)
        else { return nil }
        return Self.makePhoto(image)
    }

    func delete(studio: Bool) { try? FileManager.default.removeItem(at: fileURL(studio: studio)) }

    private static func makePhoto(_ image: UIImage) -> WallpaperPhoto {
        let sample = ColorSampler.sample(image)
        return WallpaperPhoto(image: image, accent: sample?.accent, brightness: sample?.brightness ?? 0.5)
    }
}
