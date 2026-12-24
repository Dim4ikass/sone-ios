import ImageIO
import UIKit

/// Covers from the internet, kept in `Caches/RemoteCovers`.
enum RemoteCovers {
    private static let directory = URL.cachesDirectory.appendingPathComponent("RemoteCovers", isDirectory: true)
    private static let hosts = [".ytimg.com", ".sndcdn.com", ".scdn.co", ".spotifycdn.com", ".dzcdn.net"]
    private static let side = 480
    private static let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()

    /// Only the image servers of the known sources. A backup may contain any address.
    static func isAllowed(_ address: String) -> Bool {
        guard let url = URL(string: address), url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return hosts.contains(where: host.hasSuffix)
    }

    /// Without the network.
    static func stored(_ address: String) -> UIImage? {
        if let hit = images.object(forKey: address as NSString) { return hit }
        guard isAllowed(address), let image = UIImage(contentsOfFile: file(address).path) else { return nil }
        keep(image, for: address)
        return image
    }

    static func load(_ address: String) async -> UIImage? {
        if let image = stored(address) { return image }
        guard isAllowed(address), let url = URL(string: address),
              let data = try? await HTTP.data(URLRequest(url: url)), data.count < 10 * 1024 * 1024 else { return nil }
        return await Task.detached(priority: .utility) {
            guard let image = image(data, isLetterboxed: address.hasSuffix("/hqdefault.jpg")) else { return nil }
            keep(image, for: address)
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? image.jpegData(compressionQuality: 0.85)?.write(to: file(address), options: .atomic)
            return image
        }.value
    }

    private static func keep(_ image: UIImage, for address: String) {
        images.setObject(image, forKey: address as NSString, cost: side * side * 4)
    }

    private static func image(_ data: Data, isLetterboxed: Bool) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        guard isLetterboxed else { return UIImage(cgImage: picture) }
        // YouTube puts a wide picture into a 4:3 frame with black bars above and below.
        let height = picture.width * 9 / 16
        let frame = CGRect(x: 0, y: (picture.height - height) / 2, width: picture.width, height: height)
        return UIImage(cgImage: picture.cropping(to: frame) ?? picture)
    }

    /// FNV-1a. `hashValue` changes with every launch.
    private static func file(_ address: String) -> URL {
        let hash = address.utf8.reduce(UInt64(0xCBF2_9CE4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
        return directory.appendingPathComponent(String(hash, radix: 16) + ".jpg")
    }
}
