import ImageIO
import UIKit

/// Covers from the internet, in `ImageMemory` and in `Caches/Covers`. Every kind of place gets a picture of its own size: it is
/// read in a moment, so nothing flickers while a list scrolls.
enum CoverImageCache {
    /// Longest side in pixels.
    enum Size: Int, CaseIterable {
        case row = 192
        case card = 600
        case full = 800

        /// The smallest one that fills a square of so many points. Every iPhone with ProMotion has three pixels for a point.
        static func covering(_ points: CGFloat) -> Size {
            allCases.first { CGFloat($0.rawValue) >= points * 3 } ?? .full
        }

        /// Sizes that are at least as sharp, the smallest first.
        var sharp: [Size] {
            switch self {
            case .row: return [.row, .card, .full]
            case .card: return [.card, .full]
            case .full: return [.full]
            }
        }

        /// What may stand in for this size: sharp ones first, then the best of the others.
        var substitutes: [Size] {
            switch self {
            case .row: return [.row, .card, .full]
            case .card: return [.card, .full, .row]
            case .full: return [.full, .card, .row]
            }
        }
    }

    static let directory = URL.cachesDirectory.appendingPathComponent("Covers", isDirectory: true)
    /// Before there were two sizes.
    private static let oldDirectory = URL.cachesDirectory.appendingPathComponent("RemoteCovers", isDirectory: true)
    private static let diskLimit = 300 * 1024 * 1024
    private static let writer = DispatchQueue(label: "sone.cover-cache", qos: .utility)

    /// From memory, or decoded from the disk. A small size is also made from a larger one: a row or a quarter of a collage
    /// never decodes more pixels than it shows. Not for the main thread, see `cached`.
    static func image(_ address: String, _ size: Size) -> UIImage? {
        if let hit = ImageMemory.image(address, size) { return hit }
        let stored = storedImage(address, size)
        guard let image = stored ?? shrunk(address, size) else { return nil }
        ImageMemory.keep(image, address, size)
        if stored == nil { persist(image, address, size) }
        return image
    }

    /// From memory alone, so a view may ask for it in every pass. Another size is better than nothing.
    static func cached(_ address: String, _ size: Size) -> UIImage? {
        for candidate in size.substitutes {
            if let hit = ImageMemory.image(address, candidate) { return hit }
        }
        return nil
    }

    /// Only read a smaller file when the requested size really needs the network.
    /// Avoid downsampling a full-size file already being decoded in parallel.
    static func preview(_ address: String, for size: Size, sharpFailed: Bool = false) async -> UIImage? {
        guard size != .row, RemoteCovers.isAllowed(address), !Task.isCancelled else { return nil }
        if let hit = cached(address, size) { return hit }
        guard sharpFailed || !size.sharp.contains(where: { existingFile(address, $0) != nil }) else {
            return nil
        }
        for smaller in size.substitutes where smaller.rawValue < size.rawValue {
            guard !Task.isCancelled else { return nil }
            if let image = storedImage(address, smaller) {
                ImageMemory.keep(image, address, smaller)
                return image
            }
        }
        return nil
    }

    /// Without this, the main thread would unpack the picture while it draws the first frame with it.
    static func decoded(_ image: UIImage) -> UIImage { image.preparingForDisplay() ?? image }

    /// Small copy of a picture on the disk.
    static func thumbnail(of file: URL, _ size: Size = .row) -> UIImage? {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
        return image(data, side: size.rawValue, isLetterboxed: false)
    }

    /// Nil when the data is not a picture.
    static func save(_ data: Data, for address: String, _ size: Size, isLetterboxed: Bool) -> UIImage? {
        guard let image = image(data, side: size.rawValue, isLetterboxed: isLetterboxed) else { return nil }
        ImageMemory.keep(image, address, size)
        persist(image, address, size)
        return image
    }

    static func clear() {
        ImageMemory.clear()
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

    /// Old library snapshots can name the same public artwork on the other CDN.
    private static func existingFile(_ address: String, _ size: Size) -> URL? {
        let original = file(address, size)
        if FileManager.default.fileExists(atPath: original.path) { return original }
        guard let mirror = CoverAddress.alternate(address) else { return nil }
        let alternate = file(mirror, size)
        return FileManager.default.fileExists(atPath: alternate.path) ? alternate : nil
    }

    private static func storedImage(_ address: String, _ size: Size) -> UIImage? {
        guard let stored = existingFile(address, size) else { return nil }
        return UIImage(contentsOfFile: stored.path).map(decoded)
    }

    private static func shrunk(_ address: String, _ size: Size) -> UIImage? {
        for larger in size.sharp.dropFirst() {
            if let source = existingFile(address, larger), let image = thumbnail(of: source, size) { return image }
        }
        return nil
    }

    /// Publish decoded pixels first. A fast scroll must not retain an unbounded queue of images.
    private static func persist(_ image: UIImage, _ address: String, _ size: Size) {
        writer.async { [weak image] in
            guard let image, ImageMemory.image(address, size) === image else { return }
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? image.jpegData(compressionQuality: 0.85)?.write(to: file(address, size), options: .atomic)
        }
    }

    private static func image(_ data: Data, side: Int, isLetterboxed: Bool) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            // Here, and not while the first frame with it is drawn.
            kCGImageSourceShouldCacheImmediately: true,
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

    /// FNV-1a. `hashValue` changes with every launch.
    private static func file(_ address: String, _ size: Size) -> URL {
        let hash = address.utf8.reduce(UInt64(0xCBF2_9CE4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
        return directory.appendingPathComponent("\(String(hash, radix: 16))-\(size.rawValue).jpg")
    }
}
