import AVFoundation

/// Songs that the user wants to keep on the device, in `Application Support/OfflineTracks`.
///
/// `AudioStreamCache` deletes what was not played for long. Nothing here goes away before the user says so.
/// They always have the best quality that the site offers, whatever is set for streaming.
/// The file is the truth, the library only remembers it: `cached_path` holds "offline:" and the name.
actor OfflineStorage {
    static let shared = OfflineStorage()

    static let folder = URL.applicationSupportDirectory
        .appendingPathComponent("OfflineTracks", isDirectory: true)
    private static let formats = ["m4a", "mp3"]
    private static let partSuffix = ".part"
    private static let pieceSize: Int64 = 512 * 1024

    private var isPrepared = false
    private var transfers = 0
    var isBusy: Bool { transfers > 0 }
    /// Room under the limit of the user that downloads have taken before their files are complete.
    private var claims = OfflineClaims()

    private init() {}

    // MARK: - Reading

    /// Nil unless the whole song is here.
    static func file(for track: Track) -> URL? {
        guard let name = track.storageName else { return nil }
        return formats.map { folder.appendingPathComponent("\(name).\($0)") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func contains(file name: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path)
    }

    static func size(of url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }

    /// All songs in the folder.
    static func files() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { formats.contains($0.pathExtension) }
    }

    /// Names of the songs, such as "youtube:abc".
    static func storedKeys() -> [String] { files().compactMap(key) }

    static func key(of url: URL) -> String? { url.deletingPathExtension().lastPathComponent.removingPercentEncoding }

    /// Bytes of the complete songs. Parts of running downloads are left out, `claims` covers them.
    private static func storedSize() -> Int64 { files().reduce(0) { $0 + size(of: $1) } }

    /// Without a limit the folder does not have to be read.
    private static func taken(under quota: OfflineQuota) -> Int64 {
        quota.byteLimit == nil ? 0 : storedSize()
    }


    // MARK: - Writing

    /// Returns when the song is on disk. Throws `OfflineQuotaExceeded` when the limit of the user leaves no room.
    /// - Parameter onProgress: Received bytes, expected size and elapsed transfer time.
    func save(_ track: Track, onProgress: @Sendable (Int64, Int64, TimeInterval) -> Void) async throws -> URL {
        try prepare()
        if let url = Self.file(for: track) { return url }
        guard let name = track.storageName else { throw OnlineFailure.unavailable }
        transfers += 1
        let claim = UUID()
        let part = Self.folder.appendingPathComponent(claim.uuidString + Self.partSuffix)
        defer {
            transfers -= 1
            try? FileManager.default.removeItem(at: part)
            claims.release(claim)
        }

        let format: String
        if let cached = await AudioStreamCache.shared.bestFile(for: track) {
            // Played before in the best quality, so nothing has to be loaded again.
            try reserve(Self.size(of: cached), of: name, for: claim)
            try FileManager.default.copyItem(at: cached, to: part)
            format = cached.pathExtension
        } else {
            format = try await load(track, into: part, name: name, claim: claim, onProgress: onProgress)
        }
        try Task.checkCancellation()
        // Nothing suspends from here on. Another run for the same song may have finished in the meantime.
        if let url = Self.file(for: track) { return url }
        // The user may have lowered the limit while the song was loading.
        let quota = OfflineQuota.stored()
        let taken = Self.taken(under: quota)
        guard quota.fits(Self.size(of: part), beside: taken) else {
            throw OfflineQuotaExceeded(isFull: quota.isFull(beside: taken))
        }
        let url = Self.folder.appendingPathComponent("\(name).\(format)")
        try FileManager.default.moveItem(at: part, to: url)
        // Only a file that plays counts as downloaded.
        guard let audio = try? AVAudioFile(forReading: url), audio.length > 0 else {
            try? FileManager.default.removeItem(at: url)
            throw PlaybackError.unreadableSource
        }
        return url
    }

    private func reserve(_ bytes: Int64, of name: String, for claim: UUID) throws {
        let quota = OfflineQuota.stored()
        try claims.claim(bytes, of: name, for: claim, stored: Self.taken(under: quota), quota: quota)
    }

    /// Returns the extension of the file.
    private func load(
        _ track: Track, into part: URL, name: String, claim: UUID,
        onProgress: @Sendable (Int64, Int64, TimeInterval) -> Void
    ) async throws -> String {
        // Skip resolution when no space remains. Use actual bytes once resolved.
        let quota = OfflineQuota.stored()
        try claims.check(1, of: name, stored: Self.taken(under: quota), quota: quota)
        var audio = try await SongResolver.audio(for: track, quality: .max)
        // A download that was cancelled meanwhile must not take room from the others.
        try Task.checkCancellation()
        // The whole size is taken before the first byte is written.
        try reserve(audio.size, of: name, for: claim)
        try Data().write(to: part)
        let handle = try FileHandle(forWritingTo: part)
        defer { try? handle.close() }
        let size = audio.size
        let started = ProcessInfo.processInfo.systemUptime
        onProgress(0, size, 0)
        func append(_ bytes: Data, through end: Int64) throws {
            try Task.checkCancellation()
            try handle.write(contentsOf: bytes)
            onProgress(end, size, ProcessInfo.processInfo.systemUptime - started)
        }
        var start: Int64 = 0
        while start < size {
            try Task.checkCancellation()
            let end = min(start + Self.pieceSize, size)
            // Segmented audio already loads several parts concurrently. For a single resource,
            // fetch just one more range alongside the current one and always write in order.
            if audio.parts.count == 1, end < size {
                let source = audio
                let nextEnd = min(end + Self.pieceSize, size)
                async let following = source.bytes(end..<nextEnd)
                try append(try await audio.load(start..<end), through: end)
                do {
                    try append(try await following, through: nextEnd)
                } catch let error as OnlineFailure where error.isExpiredLink {
                    // Only the foreground reader renews links, including an expired prefetched one.
                    try Task.checkCancellation()
                    try append(try await audio.load(end..<nextEnd), through: nextEnd)
                }
                start = nextEnd
            } else {
                try append(try await audio.load(start..<end), through: end)
                start = end
            }
        }
        return audio.fileExtension
    }

    func remove(_ track: Track) {
        if let url = Self.file(for: track) { remove(url) }
    }

    func remove(_ url: URL) { try? FileManager.default.removeItem(at: url) }

    func clear() {
        try? FileManager.default.removeItem(at: Self.folder)
        isPrepared = false
    }

    /// Removes the remains of downloads that ended with the app.
    private func prepare() throws {
        guard !isPrepared else { return }
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        for file in try FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)
        where file.lastPathComponent.hasSuffix(Self.partSuffix) {
            try? FileManager.default.removeItem(at: file)
        }
        // The songs can be loaded again, they must not fill the iCloud storage of the user.
        var folder = Self.folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        isPrepared = true
    }
}

extension LibraryDatabase {
    private static let mark = "offline:"

    /// IDs of the downloaded songs, newest first.
    func downloads() throws -> [String] {
        try open().rows("""
        SELECT id FROM tracks WHERE cached_path GLOB 'offline:*' ORDER BY last_accessed_at DESC,id DESC
        """).compactMap { $0["id"] }
    }

    /// Whatever is kept on the device belongs to the library.
    func saveDownload(_ url: URL, of id: String) throws {
        try open().rows("""
        UPDATE tracks SET cached_path=?,cached_size_bytes=CAST(? AS INTEGER),last_accessed_at=unixepoch(),preview=0
        WHERE id=? AND source!='local'
        """, [Self.mark + url.lastPathComponent, String(OfflineStorage.size(of: url)), id])
    }

    func removeDownload(of id: String) throws {
        try open().rows("""
        UPDATE tracks SET cached_path=NULL,cached_size_bytes=0,last_accessed_at=NULL WHERE id=? AND source!='local'
        """, [id])
    }

    /// Brings the library in line with the files. A restored device has no files, a restored backup knows nothing
    /// about them. Returns files that belong to no song of the library.
    func synchronizeDownloads() throws -> [URL] {
        let db = try open()
        return try db.transaction {
            var known: Set<String> = []
            for row in try db.rows("SELECT id,cached_path FROM tracks WHERE cached_path GLOB 'offline:*'") {
                guard let id = row["id"], let path = row["cached_path"] else { continue }
                let name = String(path.dropFirst(Self.mark.count))
                if OfflineStorage.contains(file: name) { known.insert(name) } else { try removeDownload(of: id) }
            }
            return try OfflineStorage.files().filter { url in
                guard !known.contains(url.lastPathComponent) else { return false }
                let parts = (OfflineStorage.key(of: url) ?? "").split(separator: ":", maxSplits: 1).map(String.init)
                guard parts.count == 2, let id = try db.rows(
                    "SELECT id FROM tracks WHERE source=? AND external_id=?", parts
                ).first?["id"] else { return true }
                try saveDownload(url, of: id)
                return false
            }
        }
    }
}
