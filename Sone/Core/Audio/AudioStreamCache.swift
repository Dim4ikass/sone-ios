import Foundation

/// Loads audio from the internet into `Caches/AudioCache` and keeps it there for the next time.
///
/// A track can play while the rest of it is still loading. The bytes go from the network to the disk
/// in pieces of 512 KB, so the length of a track does not matter for the memory. When the cache is
/// full, the tracks that were not played for the longest time are deleted. The limit is the
/// setting `cache_limit_bytes`, 2 GB by default.
actor AudioStreamCache {
    static let shared = AudioStreamCache()

    enum Stream {
        case complete(URL)
        case growing(GrowingFile, duration: TimeInterval)
    }

    private struct Download {
        let id: UUID
        /// Ends as soon as the length of the file is known.
        let opening: Task<Stream, Error>
        /// Loads all pieces.
        var filling: Task<URL, Error>?
    }

    /// Every client of YouTube gets a second chance.
    private static let renewals = YouTube.clients.count * 2
    private static let partSuffix = ".part"
    /// Core Audio cannot open WebM and Opus.
    private static let formats = ["m4a", "mp3"]

    private let folder = URL.cachesDirectory.appendingPathComponent("AudioCache", isDirectory: true)
    private var downloads: [String: Download] = [:]
    /// Names of the tracks that must not be deleted now.
    private var kept: Set<String> = []
    private var isPrepared = false

    private init() {}

    // MARK: - Access

    /// Returns as soon as the first piece is there.
    func open(_ track: Track) async throws -> Stream {
        try prepare()
        guard let name = Self.name(track) else { throw OnlineFailure.unavailable }
        if let url = stored(name) {
            // The date is the last access, `trim` goes by it.
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
            return .complete(url)
        }
        if let download = downloads[name] { return try await download.opening.value }

        let id = UUID()
        let opening = Task { try await self.begin(track, name: name, id: id) }
        downloads[name] = Download(id: id, opening: opening)
        do {
            return try await opening.value
        } catch {
            forget(name, id: id)
            throw error
        }
    }

    /// Returns when the whole track is on disk.
    func file(for track: Track) async throws -> URL {
        switch try await open(track) {
        case .complete(let url):
            return url
        case .growing(let file, _):
            guard let name = Self.name(track) else { throw OnlineFailure.unavailable }
            if let filling = downloads[name]?.filling { return try await filling.value }
            guard let url = stored(name) else { throw file.failure ?? CancellationError() }
            return url
        }
    }

    /// Protects these tracks and stops all other downloads.
    func keep(_ tracks: [Track]) {
        kept = Set(tracks.compactMap(Self.name))
        for (name, download) in downloads where !kept.contains(name) {
            download.opening.cancel()
            download.filling?.cancel()
            downloads[name] = nil
        }
    }

    /// Names of the tracks that play without the network, such as "youtube:abc".
    func storedKeys() throws -> [String] {
        try prepare()
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { Self.formats.contains($0.pathExtension) }
            .compactMap { $0.deletingPathExtension().lastPathComponent.removingPercentEncoding }
    }

    /// A cancelled download may end when a new one for the same track is already running.
    private func forget(_ name: String, id: UUID) {
        if downloads[name]?.id == id { downloads[name] = nil }
    }

    func remove(_ track: Track) {
        guard let url = Self.name(track).flatMap(stored) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Network

    private func begin(_ track: Track, name: String, id: UUID) async throws -> Stream {
        var audio = try await SongResolver.audio(for: track)
        let first = try await load(0..<min(GrowingFile.pieceSize, audio.size), of: &audio)

        guard downloads[name]?.id == id else { throw CancellationError() }
        let part = folder.appendingPathComponent(id.uuidString + Self.partSuffix)
        let file = try GrowingFile(url: part, size: audio.size)
        try file.write(first, piece: 0)
        let rest = audio
        downloads[name]?.filling = Task { try await self.fill(file, from: rest, name: name, id: id) }
        return .growing(file, duration: audio.duration)
    }

    private func fill(_ file: GrowingFile, from source: RemoteAudio, name: String, id: UUID) async throws -> URL {
        defer { forget(name, id: id) }
        var audio = source
        do {
            while let piece = file.missingPiece() {
                try file.write(try await load(file.range(of: piece), of: &audio), piece: piece)
            }
            // Open readers keep their access, renaming does not touch the content.
            return try store(file.url, as: "\(name).\(audio.fileExtension)")
        } catch {
            file.fail(error)
            try? FileManager.default.removeItem(at: file.url)
            throw error
        }
    }

    /// Asks for a new link when the server does not accept the old one any more. Links to audio expire,
    /// and YouTube refuses some clients in the middle of a track.
    private func load(_ range: Range<Int64>, of audio: inout RemoteAudio) async throws -> Data {
        var renewals = 0
        while true {
            do {
                return try await audio.bytes(range)
            } catch let error as OnlineFailure {
                guard error.isExpiredLink, renewals < Self.renewals else { throw error }
                renewals += 1
                audio = try await audio.renewed()
            }
        }
    }

    // MARK: - Disk

    /// Percent encoding keeps every key unique and leaves no character with a meaning in a path.
    private static func name(_ track: Track) -> String? {
        guard case .online(let song) = track.source else { return nil }
        return "\(song.site.rawValue):\(song.id)".addingPercentEncoding(withAllowedCharacters: .alphanumerics)
    }

    private func stored(_ name: String) -> URL? {
        Self.formats.map { folder.appendingPathComponent("\(name).\($0)") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Removes the remains of downloads that ended with the app.
    private func prepare() throws {
        guard !isPrepared else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        where file.lastPathComponent.hasSuffix(Self.partSuffix) {
            try? FileManager.default.removeItem(at: file)
        }
        isPrepared = true
    }

    private func store(_ file: URL, as name: String) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)
        try FileManager.default.moveItem(at: file, to: url)
        Task { await self.trim() }
        return url
    }

    private func trim() async {
        guard let limit = try? await LibraryDatabase.shared.cacheLimit() else { return }
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        let files = urls.compactMap { url -> (url: URL, size: Int64, used: Date)? in
            guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
            return (url, Int64(values.fileSize ?? 0), values.contentModificationDate ?? .distantPast)
        }
        var total = files.reduce(0) { $0 + $1.size }
        for file in files.sorted(by: { $0.used < $1.used }) where total > limit {
            let name = file.url.deletingPathExtension().lastPathComponent
            guard !kept.contains(name), !file.url.lastPathComponent.hasSuffix(Self.partSuffix) else { continue }
            guard (try? FileManager.default.removeItem(at: file.url)) != nil else { continue }
            total -= file.size
        }
    }
}
