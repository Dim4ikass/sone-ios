import UIKit

/// Covers that the user has chosen for playlists, in Application Support. The database holds "ios:<file name>": the
/// Windows version keeps its own paths in the same column, and none of the two can open those of the other.
enum PlaylistCoverStore {
    private static let prefix = "ios:"
    private static let folder = URL.applicationSupportDirectory
        .appending(path: "PlaylistCovers", directoryHint: .isDirectory)
    /// Enough for the largest cover on a 3x screen.
    static let side: CGFloat = 800

    private static let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()

    /// Nil for a cover from a computer, and when the file did not come along with a backup.
    static func image(_ path: String) -> UIImage? {
        guard let file = file(path) else { return nil }
        if let hit = images.object(forKey: path as NSString) { return hit }
        guard let image = UIImage(contentsOfFile: file.path) else { return nil }
        images.setObject(image, forKey: path as NSString, cost: Int(side * side) * 4)
        return image
    }

    /// Every cover gets a new name, so no screen can go on showing the old one. Call it off the main thread.
    static func save(_ image: UIImage) throws -> String {
        guard let jpeg = image.jpegData(compressionQuality: 0.88) else { throw CocoaError(.fileWriteUnknown) }
        let name = UUID().uuidString + ".jpg"
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try jpeg.write(to: folder.appending(path: name, directoryHint: .notDirectory), options: .atomic)
        return prefix + name
    }

    static func delete(_ path: String) {
        guard let file = file(path) else { return }
        images.removeObject(forKey: path as NSString)
        try? FileManager.default.removeItem(at: file)
    }

    static func clear() {
        images.removeAllObjects()
        try? FileManager.default.removeItem(at: folder)
    }

    private static func file(_ path: String) -> URL? {
        guard path.hasPrefix(prefix), path.hasSuffix(".jpg"), !path.contains("/") else { return nil }
        return folder.appending(path: String(path.dropFirst(prefix.count)), directoryHint: .notDirectory)
    }
}
