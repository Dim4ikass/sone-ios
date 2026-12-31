import AVFoundation

/// Audio that the engine can schedule right away.
///
/// `@unchecked Sendable`: it is created on a background task and used only on the main actor after that.
final class PlayableSource: @unchecked Sendable {
    enum Content {
        case file(AVAudioFile)
        /// A file that is still loading. Its length comes from the server, not from the file.
        case stream(StreamDecoder, duration: TimeInterval)
    }

    let content: Content
    let format: AVAudioFormat
    let info: SourceInfo

    init(content: Content, platform: AudioPlatform?, fileKind: String?) {
        self.content = content
        switch content {
        case .file(let file): format = file.processingFormat
        case .stream(let decoder, _): format = decoder.format
        }
        info = SourceInfo(
            platform: platform,
            fileKind: fileKind,
            sampleRate: format.sampleRate,
            channelCount: Int(format.channelCount)
        )
    }

    var duration: TimeInterval {
        switch content {
        case .file(let file): return Double(file.length) / file.processingFormat.sampleRate
        case .stream(_, let duration): return duration
        }
    }

    /// Nil unless the whole file is on disk.
    var fileURL: URL? {
        if case .file(let file) = content { return file.url }
        return nil
    }
}

enum AudioSourceLoader {
    /// Opens the track off the main thread: parsing a long MP3 takes time.
    /// A stream returns as soon as it can play, or with `isComplete` once all of it is on disk.
    static func load(_ track: Track, isComplete: Bool = false) async throws -> PlayableSource {
        try Task.checkCancellation()
        switch track.source {
        case .file(let url):
            return try await open(url, platform: .local)
        case .online:
            return try await open(track, isComplete: isComplete)
        }
    }

    private static func open(_ url: URL, platform: AudioPlatform?) async throws -> PlayableSource {
        try await Task.detached(priority: .userInitiated) {
            guard let file = try? AVAudioFile(forReading: url), file.length > 0 else {
                throw PlaybackError.unreadableSource
            }
            return PlayableSource(content: .file(file), platform: platform, fileKind: url.pathExtension.uppercased())
        }.value
    }

    private static func open(_ track: Track, isComplete: Bool) async throws -> PlayableSource {
        // A download of the user needs no network.
        if let url = OfflineStorage.file(for: track) {
            let platform = isComplete ? await SongResolver.platform(of: track) : SourceInfo(expecting: track).platform
            if let source = try? await open(url, platform: platform) { return source }
        }
        try Task.checkCancellation()
        let cache = AudioStreamCache.shared
        let url: URL
        if isComplete {
            url = try await cache.file(for: track)
        } else {
            switch try await cache.open(track) {
            case .complete(let stored):
                url = stored
            case .growing(let file, let duration, let platform):
                if let decoder = try? await StreamDecoder.open(file) {
                    return PlayableSource(content: .stream(decoder, duration: duration), platform: platform, fileKind: "AAC")
                }
                // Core Audio cannot read every kind of file before its end has arrived.
                try Task.checkCancellation()
                url = try await cache.file(for: track)
            }
        }

        try Task.checkCancellation()
        let platform = isComplete ? await SongResolver.platform(of: track) : SourceInfo(expecting: track).platform
        do {
            return try await open(url, platform: platform)
        } catch {
            // A damaged file must not stay in the cache.
            await cache.remove(track)
            throw error
        }
    }
}
