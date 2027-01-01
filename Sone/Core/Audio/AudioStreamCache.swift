import Foundation

/// Loads audio from the internet into `Caches/AudioCache` and keeps it there for the next time.
///
/// A track can play while the rest of it is still loading. The bytes go from the network to the disk
/// in pieces of at most 256 KiB, so the length of a track does not matter for the memory. When the cache is
/// full, the tracks that were not played for the longest time are deleted. The limit is the
/// setting `cache_limit_bytes`, 2 GB by default.
///
/// The name of a file ends with its quality, such as "youtube%3Aabc-max.m4a". A better file than the wanted one is
/// always welcome. A worse one plays only without the network.
///
/// `cacheAhead` in `AudioStreamCache+Ahead.swift` loads what nobody waits for.
actor AudioStreamCache {
    static let shared = AudioStreamCache()

    enum Stream {
        case complete(URL)
        case growing(GrowingFile, duration: TimeInterval, platform: AudioPlatform)
    }

    struct Download {
        let id: UUID
        /// Ends as soon as the length of the file is known.
        let opening: Task<Stream, Error>
        /// Loads all pieces.
        var filling: Task<URL, Error>?
    }

    static let partSuffix = ".part"
    /// Stands in front of the quality. Percent encoding leaves it out of every `storageName`.
    private static let mark = "-"
    /// Core Audio cannot open WebM and Opus.
    private static let formats = ["m4a", "mp3"]

    static let folder = URL.cachesDirectory.appendingPathComponent("AudioCache", isDirectory: true)
    let folder = AudioStreamCache.folder
    private(set) var downloads: [String: Download] = [:]
    // Never persist a temporary playback address.
    var upcoming: (name: String, quality: StreamQuality, audio: RemoteAudio, until: TimeInterval)?
    // One bounded prefix survives a skip that cancels a speculative disk write.
    var prefix: (name: String, requested: StreamQuality, audio: RemoteAudio, bytes: Data)?
    /// Names of the tracks that must not be deleted now.
    private var kept: Set<String> = []
    private var isPrepared = false

    private init() {}

    // MARK: - Access

    /// Returns as soon as the first piece is there.
    func open(_ track: Track) async throws -> Stream {
        try Task.checkCancellation()
        try prepare()
        let quality = NetworkStatus.shared.streamQuality
        guard let name = track.storageName else { throw OnlineFailure.unavailable }
        if let url = stored(name, atLeast: quality) { return .complete(touched(url)) }
        if let download = downloads[name] { return try await download.opening.value }

        let id = UUID()
        let opening = Task { try await self.begin(track, name: name, id: id, quality: quality) }
        downloads[name] = Download(id: id, opening: opening)
        do {
            return try await opening.value
        } catch {
            forget(name, id: id)
            if error is URLError, let url = stored(name) { return .complete(touched(url)) }
            throw error
        }
    }

    /// The date is the last access, `trim` goes by it.
    private func touched(_ url: URL) -> URL {
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return url
    }

    /// Returns when the whole track is on disk.
    func file(for track: Track) async throws -> URL {
        switch try await open(track) {
        case .complete(let url):
            return url
        case .growing(let file, _, _):
            guard let name = track.storageName else { throw OnlineFailure.unavailable }
            if let filling = downloads[name]?.filling { return try await filling.value }
            guard let url = stored(name) else { throw file.failure ?? CancellationError() }
            return url
        }
    }

    /// The whole track as soon as its download has ended. Never starts one.
    func loadedFile(for track: Track) async -> URL? {
        guard let name = track.storageName else { return nil }
        if let filling = downloads[name]?.filling { return try? await filling.value }
        return stored(name)
    }

    /// Protects these tracks and stops all other downloads.
    func keep(_ tracks: [Track]) {
        if Task.isCancelled && !tracks.isEmpty { return }
        kept = Set(tracks.compactMap(\.storageName))
        if kept.isEmpty { upcoming = nil }
        if let prefix, !kept.contains(prefix.name) { self.prefix = nil }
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
            .compactMap { Self.name(of: $0).removingPercentEncoding }
    }

    /// A cancelled download may end when a new one for the same track is already running.
    private func forget(_ name: String, id: UUID) {
        if downloads[name]?.id == id { downloads[name] = nil }
    }

    /// Nil unless the whole track is here in the best quality.
    func bestFile(for track: Track) -> URL? { track.storageName.flatMap { stored($0, atLeast: .max) } }

    /// Stops all downloads and deletes everything.
    func clear() {
        keep([])
        try? FileManager.default.removeItem(at: folder)
        isPrepared = false
    }

    /// Deletes everything that is not needed for the current and the next track.
    func removeUnused() {
        prefix = nil
        upcoming = nil
        let parts = Set(downloads.values.map { $0.id.uuidString + Self.partSuffix })
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for url in urls where !parts.contains(url.lastPathComponent) && !kept.contains(Self.name(of: url)) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Also ends its download.
    func remove(_ track: Track) {
        guard let name = track.storageName else { return }
        if prefix?.name == name { prefix = nil }
        if upcoming?.name == name { upcoming = nil }
        let download = downloads.removeValue(forKey: name)
        download?.opening.cancel()
        download?.filling?.cancel()
        for url in files(name) { try? FileManager.default.removeItem(at: url) }
    }

    // MARK: - Network

    private func begin(_ track: Track, name: String, id: UUID, quality: StreamQuality) async throws -> Stream {
        var audio: RemoteAudio
        let layout: GrowingFile.Layout
        let first: Data
        // A partial download still needs the network. Respect a change to cellular quality.
        if let prefix, prefix.name == name, prefix.requested == quality {
            self.prefix = nil
            audio = prefix.audio
            first = prefix.bytes
            layout = GrowingFile.Layout(size: audio.size, cachedBytes: first.count)
        } else {
            audio = try await resolveUpcoming(track, name: name, quality: quality)
            try Task.checkCancellation()
            layout = GrowingFile.Layout(size: audio.size, fastStart: NetworkStatus.shared.isUnmeteredWiFi)
            first = try await audio.load(layout.range(of: 0))
        }

        guard downloads[name]?.id == id else { throw CancellationError() }
        let part = folder.appendingPathComponent(id.uuidString + Self.partSuffix)
        let file = try GrowingFile(url: part, layout: layout)
        try file.write(first, piece: 0)
        let rest = audio
        downloads[name]?.filling = Task { try await self.fill(file, from: rest, name: name, id: id) }
        let platform: AudioPlatform
        switch audio.origin {
        case .youtube: platform = .youtube
        case .soundcloud: platform = .soundcloud
        }
        return .growing(file, duration: audio.duration, platform: platform)
    }

    private func fill(_ file: GrowingFile, from source: RemoteAudio, name: String, id: UUID) async throws -> URL {
        defer { forget(name, id: id) }
        var audio = source
        do {
            while let piece = file.missingPiece() {
                try Task.checkCancellation()
                let bytes = try await audio.load(file.layout.range(of: piece))
                try Task.checkCancellation()
                try file.write(bytes, piece: piece)
            }
            // Open readers keep their access, renaming does not touch the content.
            return try store(file.url, as: name, audio.quality, audio.fileExtension)
        } catch {
            if !Task.isCancelled {
                DiagnosticLog.shared.add(.warning, .cache, "\(name.removingPercentEncoding ?? name): \(DiagnosticLog.describe(error))")
            }
            file.fail(error)
            try? FileManager.default.removeItem(at: file.url)
            throw error
        }
    }

    // MARK: - Disk

    /// The best file of a track, if it is good enough.
    func stored(_ name: String, atLeast quality: StreamQuality = .saver) -> URL? {
        files(name).first { Self.quality(of: $0) >= quality }
    }

    /// All files of a track, best first.
    private func files(_ name: String) -> [URL] {
        let endings = StreamQuality.allCases.reversed().map { Self.mark + $0.rawValue } + [""]
        return endings
            .flatMap { ending in Self.formats.map { folder.appendingPathComponent("\(name)\(ending).\($0)") } }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
            .sorted { Self.quality(of: $0) > Self.quality(of: $1) }
    }

    /// Older versions of the app wrote no quality. Their M4A was the best of YouTube, their MP3 the standard of
    /// SoundCloud.
    private static func quality(of url: URL) -> StreamQuality {
        let parts = url.deletingPathExtension().lastPathComponent.components(separatedBy: mark)
        return parts.dropFirst().last.flatMap(StreamQuality.init(rawValue:)) ?? (url.pathExtension == "m4a" ? .max : .standard)
    }

    /// `storageName` of the track.
    private static func name(of url: URL) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        return name.components(separatedBy: mark).first ?? name
    }

    /// Removes the remains of downloads that ended with the app.
    func prepare() throws {
        guard !isPrepared else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        where file.lastPathComponent.hasSuffix(Self.partSuffix) {
            try? FileManager.default.removeItem(at: file)
        }
        isPrepared = true
    }

    /// Worse files of the same track are not needed any more. Open ones stay readable.
    func store(_ file: URL, as name: String, _ quality: StreamQuality, _ format: String) throws -> URL {
        for old in files(name) where Self.quality(of: old) <= quality { try? FileManager.default.removeItem(at: old) }
        let url = folder.appendingPathComponent("\(name)\(Self.mark)\(quality.rawValue).\(format)")
        try FileManager.default.moveItem(at: file, to: url)
        Task { await self.trim() }
        return url
    }

    func trim() async {
        guard let limit = try? await LibraryDatabase.shared.cacheLimit() else { return }
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        let files = urls.compactMap { url -> (url: URL, size: Int64, used: Date)? in
            guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
            return (url, Int64(values.fileSize ?? 0), values.contentModificationDate ?? .distantPast)
        }
        var total = files.reduce(0) { $0 + $1.size }
        for file in files.sorted(by: { $0.used < $1.used }) where total > limit {
            guard !kept.contains(Self.name(of: file.url)), !file.url.lastPathComponent.hasSuffix(Self.partSuffix) else { continue }
            guard (try? FileManager.default.removeItem(at: file.url)) != nil else { continue }
            total -= file.size
        }
    }
}
