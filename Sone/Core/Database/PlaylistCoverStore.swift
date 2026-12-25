import UIKit

/// Covers that the user has chosen for playlists, in Application Support. The database holds "ios:<file name>": the
/// Windows version keeps its own paths in the same column, and none of the two can open those of the other.
enum PlaylistCoverStore {
    private static let prefix = "ios:"
    private static let folder = URL.applicationSupportDirectory
        .appending(path: "PlaylistCovers", directoryHint: .isDirectory)
    /// Enough for the largest cover on a 3x screen.
    static let side: CGFloat = 800

    /// False for a cover from a computer, and when the file did not come along with a backup.
    static func has(_ path: String) -> Bool { file(path).map { FileManager.default.fileExists(atPath: $0.path) } ?? false }

    /// Not for the main thread: reads and decodes the file. See `CoverImageCache.cached` for the picture in memory.
    static func image(_ path: String, _ size: CoverImageCache.Size) -> UIImage? {
        guard let file = file(path) else { return nil }
        if let hit = ImageMemory.image(path, size) { return hit }
        guard let image = CoverImageCache.thumbnail(of: file, size) else { return nil }
        ImageMemory.keep(image, path, size)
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
        ImageMemory.remove(path)
        try? FileManager.default.removeItem(at: file)
    }

    static func clear() {
        ImageMemory.clear()
        try? FileManager.default.removeItem(at: folder)
    }

    private static func file(_ path: String) -> URL? {
        guard path.hasPrefix(prefix), path.hasSuffix(".jpg"), !path.contains("/") else { return nil }
        return folder.appending(path: String(path.dropFirst(prefix.count)), directoryHint: .notDirectory)
    }
}
