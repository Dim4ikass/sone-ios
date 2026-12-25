import AVFoundation
import ImageIO
import UIKit

enum CoverCache {
    static let directory = URL.cachesDirectory.appendingPathComponent("SoneCovers", isDirectory: true)
    private static let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()

    static func image(_ name: String, _ size: CoverImageCache.Size = .full) -> UIImage? {
        guard !name.contains("/"), name.hasSuffix(".jpg") else { return nil }
        if let hit = cached(name, size) { return hit }
        let file = directory.appendingPathComponent(name)
        guard let image = size == .row ? CoverImageCache.thumbnail(of: file) : UIImage(contentsOfFile: file.path) else {
            return nil
        }
        let side = min(480, size.rawValue)
        images.setObject(image, forKey: key(name, size), cost: side * side * 4)
        return image
    }

    static func cached(_ name: String, _ size: CoverImageCache.Size) -> UIImage? { images.object(forKey: key(name, size)) }

    private static func key(_ name: String, _ size: CoverImageCache.Size) -> NSString { "\(size.rawValue) \(name)" as NSString }

    static func save(_ data: Data) -> String? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 480]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let jpeg = UIImage(cgImage: thumb).jpegData(compressionQuality: 0.82) else { return nil }
        let name = UUID().uuidString + ".jpg"
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try jpeg.write(to: directory.appendingPathComponent(name), options: .atomic)
            return name
        } catch { return nil }
    }

    static func clear() {
        images.removeAllObjects()
        try? FileManager.default.removeItem(at: directory)
    }
}

struct ScannedAudio {
    let path, stamp: String
    let fields: [String?]?
}

enum LocalLibraryScanner {
    static let formats = Set(["flac","mp3","m4a","wav"])
    static var root: URL { URL.documentsDirectory.resolvingSymlinksInPath() }

    static func url(_ path: String) -> URL? {
        guard path.hasPrefix("ios:"), !path.dropFirst(4).isEmpty else { return nil }
        let base = root
        let candidate = base.appendingPathComponent(String(path.dropFirst(4)))
        let url = candidate.resolvingSymlinksInPath()
        guard url.path == candidate.path else { return nil }
        guard url.path.hasPrefix(base.path + "/"), formats.contains(url.pathExtension.lowercased()) else { return nil }
        return url
    }

    static func scan() async throws -> (LibrarySnapshot, [String]) {
        let db = LibraryDatabase.shared
        let existing = try await db.fileIndex()
        let base = root
        let keys: Set<URLResourceKey> = [.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey,.contentModificationDateKey]
        var incomplete = false
        guard let files = FileManager.default.enumerator(at: base, includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles,.skipsPackageDescendants], errorHandler: { _, _ in
                incomplete = true
                return false
            }) else { throw LibraryFailure.invalid }
        var records: [ScannedAudio] = []
        var skipped: [String] = []
        while let file = files.nextObject() as? URL {
            try Task.checkCancellation()
            guard formats.contains(file.pathExtension.lowercased()), file.path.hasPrefix(base.path + "/") else { continue }
            let values = try file.resourceValues(forKeys: keys)
            guard values.isRegularFile == true, values.isSymbolicLink != true else { continue }
            let path = "ios:" + String(file.path.dropFirst(base.path.count + 1))
            guard let size = values.fileSize, let date = values.contentModificationDate else { throw LibraryFailure.invalid }
            let nanos = String(format: "%.0f", date.timeIntervalSince1970 * 1_000_000_000)
            let stamp = "\(size):\(nanos)"
            let old = existing[path]
            let cached = old?["cover_path"].map { FileManager.default.fileExists(atPath: CoverCache.directory.appendingPathComponent($0).path) } ?? true
            if old?["modified"] == stamp && cached {
                records.append(ScannedAudio(path: path, stamp: stamp, fields: nil))
            } else {
                do {
                    let fields = try await read(file)
                    records.append(ScannedAudio(path: path, stamp: stamp, fields: fields))
                } catch { skipped.append(file.lastPathComponent) }
            }
        }
        guard !incomplete else { throw LibraryFailure.invalid }
        try Task.checkCancellation()
        try await db.synchronize(records)
        return (try await db.snapshot(), skipped)
    }

    private static func read(_ file: URL) async throws -> [String?] {
        let audio = try AVAudioFile(forReading: file)
        let asset = AVURLAsset(url: file)
        let duration = (try? await asset.load(.duration))?.seconds
        let seconds = duration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
            ?? Double(audio.length) / audio.processingFormat.sampleRate
        guard audio.length > 0, seconds.isFinite, seconds > 0 else { throw PlaybackError.unreadableSource }
        let tags = (try? await asset.load(.commonMetadata)) ?? []
        func tag(_ key: AVMetadataIdentifier) -> AVMetadataItem? {
            AVMetadataItem.metadataItems(from: tags, filteredByIdentifier: key).first
        }
        func text(_ key: AVMetadataIdentifier) async -> String? {
            guard let item = tag(key), let string = try? await item.load(.stringValue) else { return nil }
            let value = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : value
        }
        let parts = file.deletingPathExtension().lastPathComponent.components(separatedBy: " - ")
        let split = parts.count > 1 && !parts[0].isEmpty
        let title = await text(.commonIdentifierTitle) ?? (split ? parts.dropFirst().joined(separator: " - ") : parts[0])
        let artist = await text(.commonIdentifierArtist) ?? (split ? parts[0] : "")
        let album = await text(.commonIdentifierAlbumName) ?? ""
        var cover: String?
        if let item = tag(.commonIdentifierArtwork), let bytes = try? await item.load(.dataValue) {
            cover = autoreleasepool { CoverCache.save(bytes) }
        }
        return [title, artist, album, String(seconds), file.pathExtension.uppercased(),
                String(Int(audio.fileFormat.sampleRate)), cover]
    }
}

extension LibraryDatabase {
    func fileIndex() throws -> [String: SQLRow] {
        var index: [String: SQLRow] = [:]
        for row in try open().rows("SELECT file_path,modified,cover_path FROM tracks WHERE file_path GLOB 'ios:*'") {
            if let path = row["file_path"] { index[path] = row }
        }
        return index
    }

    func synchronize(_ records: [ScannedAudio]) throws {
        let db = try open()
        try db.transaction {
            try db.script("""
            INSERT OR IGNORE INTO library_folders(path) VALUES('ios:Documents');
            DELETE FROM folder_tracks WHERE folder_id=(SELECT id FROM library_folders WHERE path='ios:Documents');
            """)
            for record in records {
                if let fields = record.fields {
                    try db.rows("""
                    INSERT INTO tracks(file_path,modified,title,artist,album,duration_sec,format,sample_rate,cover_path)
                    VALUES(?,?,?,?,?,?,?,?,?) ON CONFLICT(file_path) DO UPDATE SET
                    modified=excluded.modified,title=excluded.title,artist=excluded.artist,album=excluded.album,
                    duration_sec=excluded.duration_sec,format=excluded.format,sample_rate=excluded.sample_rate,
                    cover_path=excluded.cover_path
                    """, [Optional(record.path), Optional(record.stamp)] + fields)
                }
                try db.rows("""
                INSERT INTO folder_tracks(folder_id,track_id)
                SELECT l.id,t.id FROM library_folders l,tracks t WHERE l.path='ios:Documents' AND t.file_path=?
                """, [record.path])
            }
            // Keep IDs referenced by history, playlists and likes even while a file is offline.
            try db.script("""
            DELETE FROM tracks WHERE file_path GLOB 'ios:*'
              AND NOT EXISTS(SELECT 1 FROM folder_tracks WHERE track_id=tracks.id)
              AND NOT EXISTS(SELECT 1 FROM favorites WHERE track_id=tracks.id)
              AND NOT EXISTS(SELECT 1 FROM playlist_tracks WHERE track_id=tracks.id)
              AND NOT EXISTS(SELECT 1 FROM play_history WHERE track_id=tracks.id);
            """)
        }
        let used = Set(try db.rows("SELECT cover_path FROM tracks WHERE cover_path IS NOT NULL").compactMap { $0["cover_path"] })
        let files = (try? FileManager.default.contentsOfDirectory(at: CoverCache.directory, includingPropertiesForKeys: nil)) ?? []
        for url in files where url.pathExtension == "jpg" && !used.contains(url.lastPathComponent) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
