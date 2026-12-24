import Foundation

/// Audio on a server.
struct StreamLocation: Equatable {
    /// Short name that stays the same when the link expires, such as "soundcloud:123".
    let key: String
    let url: URL
    var headers: [String: String] = [:]
    /// Such as "m4a" or "mp3". Core Audio cannot open WebM and Opus.
    let fileExtension: String
}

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
        case growing(GrowingFile)
    }

    private struct Download {
        let id: UUID
        /// Ends as soon as the length of the file is known.
        let opening: Task<Stream, Error>
        /// Loads all pieces.
        var filling: Task<URL, Error>?
    }

    private static let attempts = 3
    private static let partSuffix = ".part"

    private let folder = URL.cachesDirectory.appendingPathComponent("AudioCache", isDirectory: true)
    private let network: URLSession
    private var downloads: [String: Download] = [:]
    /// Names of the files that must not be deleted now.
    private var kept: Set<String> = []
    private var isPrepared = false

    private init() {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 20
        network = URLSession(configuration: configuration)
    }

    // MARK: - Access

    /// Returns as soon as the first piece is there.
    func open(_ location: StreamLocation) async throws -> Stream {
        try prepare()
        let name = fileName(location)
        let url = folder.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: url.path) {
            // The date is the last access, `trim` goes by it.
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
            return .complete(url)
        }
        if let download = downloads[name] { return try await download.opening.value }

        let id = UUID()
        let opening = Task { try await self.begin(location, name: name, id: id) }
        downloads[name] = Download(id: id, opening: opening)
        do {
            let stream = try await opening.value
            if case .complete = stream { forget(name, id: id) }
            return stream
        } catch {
            forget(name, id: id)
            throw error
        }
    }

    /// Returns when the whole track is on disk.
    func file(for location: StreamLocation) async throws -> URL {
        switch try await open(location) {
        case .complete(let url):
            return url
        case .growing:
            let name = fileName(location)
            guard let filling = downloads[name]?.filling else { return folder.appendingPathComponent(name) }
            return try await filling.value
        }
    }

    /// Protects these tracks and stops all other downloads.
    func keep(_ tracks: [Track]) {
        kept = Set(tracks.compactMap { track -> String? in
            guard case .stream(let location) = track.source else { return nil }
            return fileName(location)
        })
        for (name, download) in downloads where !kept.contains(name) {
            download.opening.cancel()
            download.filling?.cancel()
            downloads[name] = nil
        }
    }

    /// A cancelled download may end when a new one for the same track is already running.
    private func forget(_ name: String, id: UUID) {
        if downloads[name]?.id == id { downloads[name] = nil }
    }

    func remove(_ location: StreamLocation) {
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(fileName(location)))
    }

    // MARK: - Network

    private func begin(_ location: StreamLocation, name: String, id: UUID) async throws -> Stream {
        guard let scheme = location.url.scheme?.lowercased(), ["http", "https"].contains(scheme) else {
            throw URLError(.unsupportedURL)
        }
        let (part, response) = try await request(location, bytes: 0..<GrowingFile.pieceSize)
        defer { try? FileManager.default.removeItem(at: part) }

        guard response.statusCode == 206 else {
            // The server does not send pieces, this is already the whole file.
            return .complete(try store(part, as: name))
        }
        guard let size = totalSize(response) else { throw URLError(.cannotParseResponse) }
        if size <= GrowingFile.pieceSize { return .complete(try store(part, as: name)) }

        guard downloads[name]?.id == id else { throw CancellationError() }
        let file = try GrowingFile(url: folder.appendingPathComponent(id.uuidString + Self.partSuffix), size: size)
        try file.write(Data(contentsOf: part), piece: 0)
        downloads[name]?.filling = Task { try await self.fill(file, from: location, name: name, id: id) }
        return .growing(file)
    }

    private func fill(
        _ file: GrowingFile,
        from location: StreamLocation,
        name: String,
        id: UUID
    ) async throws -> URL {
        defer { forget(name, id: id) }
        do {
            while let piece = file.missingPiece() {
                let (part, response) = try await request(location, bytes: file.range(of: piece))
                defer { try? FileManager.default.removeItem(at: part) }
                guard response.statusCode == 206, totalSize(response) == file.size else {
                    throw URLError(.cannotParseResponse)
                }
                try file.write(Data(contentsOf: part), piece: piece)
            }
            // Open readers keep their access, renaming does not touch the content.
            return try store(file.url, as: name)
        } catch {
            file.fail()
            try? FileManager.default.removeItem(at: file.url)
            throw error
        }
    }

    /// Returns a temporary file. The caller deletes it.
    private func request(_ location: StreamLocation, bytes: Range<Int64>) async throws -> (URL, HTTPURLResponse) {
        var request = URLRequest(url: location.url)
        for (field, value) in location.headers { request.setValue(value, forHTTPHeaderField: field) }
        request.setValue("bytes=\(bytes.lowerBound)-\(bytes.upperBound - 1)", forHTTPHeaderField: "Range")

        var attempt = 1
        while true {
            do {
                let (url, response) = try await network.download(for: request)
                if let response = response as? HTTPURLResponse, [200, 206].contains(response.statusCode) {
                    return (url, response)
                }
                try? FileManager.default.removeItem(at: url)
                throw URLError(.badServerResponse)
            } catch {
                guard attempt < Self.attempts, !Task.isCancelled else { throw error }
                // Also ends the loop when the download is cancelled in the meantime.
                try await Task.sleep(for: .seconds(attempt))
                attempt += 1
            }
        }
    }

    /// From "bytes 0-524287/8123456".
    private func totalSize(_ response: HTTPURLResponse) -> Int64? {
        response.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last.flatMap { Int64($0) }
    }

    // MARK: - Disk

    /// Percent encoding keeps every key unique and leaves no character with a meaning in a path.
    private func fileName(_ location: StreamLocation) -> String {
        let name = location.key.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "stream"
        return "\(name).\(location.fileExtension)"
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
            let name = file.url.lastPathComponent
            guard !kept.contains(name), !name.hasSuffix(Self.partSuffix) else { continue }
            guard (try? FileManager.default.removeItem(at: file.url)) != nil else { continue }
            total -= file.size
        }
    }
}
