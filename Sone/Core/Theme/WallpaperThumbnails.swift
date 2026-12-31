import ImageIO
import UIKit

/// Small copies of the wallpapers for the settings. They stay in memory: a tile that scrolls back into view shows its
/// picture with the first frame and decodes nothing.
enum WallpaperThumbnails {
    /// A picture that is as bright as the wallpaper will be.
    struct Thumbnail: @unchecked Sendable {
        let image: UIImage
        /// Nil when nothing has to change, see `Wallpaper.needsTone`.
        let shift: Double?
    }

    private final class Entry {
        let thumbnail: Thumbnail
        init(_ thumbnail: Thumbnail) { self.thumbnail = thumbnail }
    }

    /// Longest side in pixels, enough for a tile on every iPhone.
    private static let side: CGFloat = 400
    private static let entries: NSCache<NSString, Entry> = {
        let cache = NSCache<NSString, Entry>()
        // All wallpapers of one theme.
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()

    static func cached(_ wallpaper: Wallpaper, isDark: Bool) -> Thumbnail? {
        entries.object(forKey: key(wallpaper, isDark))?.thumbnail
    }

    static func cached(_ photo: WallpaperPhoto) -> Thumbnail? { entries.object(forKey: key(photo))?.thumbnail }

    /// Reads only as much of the file as the small size needs. Nil for a wallpaper that is drawn.
    static func load(_ wallpaper: Wallpaper, isDark: Bool) async -> Thumbnail? {
        if let hit = cached(wallpaper, isDark: isDark) { return hit }
        return await Decoder.shared.decode(wallpaper, isDark: isDark)
    }

    // The design and wallpaper grids can request the same image before either has cached it.
    private actor Decoder {
        static let shared = Decoder()

        func decode(_ wallpaper: Wallpaper, isDark: Bool) -> Thumbnail? {
            if let hit = cached(wallpaper, isDark: isDark) { return hit }
            guard !Task.isCancelled, let url = wallpaper.picture(isDark: isDark) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: Int(side)
            ]
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            let image = UIImage(cgImage: picture)
            let shift = wallpaper.needsTone ? WallpaperPhoto.Tone(of: image, wallpaper: wallpaper, isDark: isDark).shift : nil
            let thumbnail = Thumbnail(image: image, shift: shift)
            keep(thumbnail, key(wallpaper, isDark))
            return thumbnail
        }

        // Every design can show the same photo. Recheck inside the actor before resizing it.
        func decode(_ photo: WallpaperPhoto) -> Thumbnail? {
            if let hit = cached(photo) { return hit }
            guard !Task.isCancelled, let small = photo.image.downscaled(toLongSide: side * 2) else { return nil }
            let thumbnail = Thumbnail(image: small, shift: nil)
            keep(thumbnail, key(photo))
            return thumbnail
        }
    }

    /// The whole photo, so that the crop still fits. Its brightness follows the theme and is left to the view.
    static func load(_ photo: WallpaperPhoto) async -> Thumbnail? {
        if let hit = cached(photo) { return hit }
        return await Decoder.shared.decode(photo)
    }

    static func clear() { entries.removeAllObjects() }

    private static func keep(_ thumbnail: Thumbnail, _ key: NSString) {
        let size = thumbnail.image.size
        entries.setObject(Entry(thumbnail), forKey: key, cost: ImageMemory.cost(width: Int(size.width), height: Int(size.height)))
    }

    private static func key(_ wallpaper: Wallpaper, _ isDark: Bool) -> NSString { "\(wallpaper.rawValue) \(isDark)" as NSString }

    private static func key(_ photo: WallpaperPhoto) -> NSString { photo.id.uuidString as NSString }
}
