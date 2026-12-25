import ImageIO
import UIKit

/// Covers from the internet, in memory and in `Caches/Covers`. Rows of lists get a small picture of their own:
/// it is read in a moment, so nothing flickers while the list scrolls.
enum CoverImageCache {
    /// Longest side in pixels.
    enum Size: Int, CaseIterable {
        case row = 192
        case full = 800
    }

    static let directory = URL.cachesDirectory.appendingPathComponent("Covers", isDirectory: true)
    /// Before there were two sizes.
    private static let oldDirectory = URL.cachesDirectory.appendingPathComponent("RemoteCovers", isDirectory: true)
    private static let diskLimit = 300 * 1024 * 1024
    private static let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 64 * 1024 * 1024
        return cache
    }()

    /// From memory, or from the disk. The small size is also made from the large one: a row or a quarter of a collage
    /// never decodes more pixels than it shows.
    static func image(_ address: String, _ size: Size) -> UIImage? {
        let key = key(address, size)
        if let hit = images.object(forKey: key) { return hit }
        guard let image = UIImage(contentsOfFile: file(address, size).path) ?? (size == .row ? shrunk(address) : nil) else {
            return nil
        }
        keep(image, key)
        return image
    }

    /// From memory alone, so a view may ask for it in every pass.
    static func cached(_ address: String, _ size: Size) -> UIImage? { images.object(forKey: key(address, size)) }

    /// Small copy of a picture on the disk, at most as large as `Size.row`.
    static func thumbnail(of file: URL) -> UIImage? {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
        return image(data, side: Size.row.rawValue, isLetterboxed: false)
    }

    /// Nil when the data is not a picture.
    static func save(_ data: Data, for address: String, _ size: Size, isLetterboxed: Bool) -> UIImage? {
        guard let image = image(data, side: size.rawValue, isLetterboxed: isLetterboxed) else { return nil }
        keep(image, key(address, size))
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? image.jpegData(compressionQuality: 0.85)?.write(to: file(address, size), options: .atomic)
        return image
    }

    static func clear() {
        images.removeAllObjects()
        try? FileManager.default.removeItem(at: directory)
    }

    /// Deletes the oldest covers when there are too many. Once per launch is enough.
    static func trim() {
        let files = FileManager.default
        try? files.removeItem(at: oldDirectory)
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        let urls = (try? files.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys))) ?? []
        let covers = urls.map { url -> (url: URL, size: Int, date: Date) in
            let values = try? url.resourceValues(forKeys: keys)
            return (url, values?.fileSize ?? 0, values?.contentModificationDate ?? .distantPast)
        }
        var total = covers.reduce(0) { $0 + $1.size }
        guard total > diskLimit else { return }
        for cover in covers.sorted(by: { $0.date < $1.date }) where total > diskLimit * 3 / 4 {
            guard (try? files.removeItem(at: cover.url)) != nil else { continue }
            total -= cover.size
        }
    }

    // MARK: - Pictures

    private static func shrunk(_ address: String) -> UIImage? {
        guard let image = thumbnail(of: file(address, .full)) else { return nil }
        let target = file(address, .row)
        Task.detached(priority: .utility) {
            try? image.jpegData(compressionQuality: 0.85)?.write(to: target, options: .atomic)
        }
        return image
    }

    private static func keep(_ image: UIImage, _ key: NSString) {
        let pixels = image.size.width * image.scale * image.size.height * image.scale
        images.setObject(image, forKey: key, cost: Int(pixels) * 4)
    }

    private static func image(_ data: Data, side: Int, isLetterboxed: Bool) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        guard isLetterboxed else { return UIImage(cgImage: picture) }
        let height = picture.width * 9 / 16
        let frame = CGRect(x: 0, y: (picture.height - height) / 2, width: picture.width, height: height)
        return UIImage(cgImage: picture.cropping(to: frame) ?? picture)
    }

    // MARK: - Names

    private static func key(_ address: String, _ size: Size) -> NSString { "\(size.rawValue) \(address)" as NSString }

    /// FNV-1a. `hashValue` changes with every launch.
    private static func file(_ address: String, _ size: Size) -> URL {
        let hash = address.utf8.reduce(UInt64(0xCBF2_9CE4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
        return directory.appendingPathComponent("\(String(hash, radix: 16))-\(size.rawValue).jpg")
    }
}
