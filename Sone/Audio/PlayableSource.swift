import AVFoundation

/// Audio that the engine can schedule right away.
///
/// `@unchecked Sendable`: it is created on a background task and used only on the main actor after that.
final class PlayableSource: @unchecked Sendable {
    enum Content {
        case loop(AVAudioPCMBuffer)
        case file(AVAudioFile)
        /// A file that is still loading. Its length comes from the track, not from the file.
        case stream(StreamDecoder, duration: TimeInterval)
    }

    let content: Content
    let format: AVAudioFormat
    let info: SourceInfo

    init(content: Content, fileKind: String?) {
        self.content = content
        switch content {
        case .loop(let buffer): format = buffer.format
        case .file(let file): format = file.processingFormat
        case .stream(let decoder, _): format = decoder.format
        }
        info = SourceInfo(
            fileKind: fileKind,
            sampleRate: format.sampleRate,
            channelCount: Int(format.channelCount)
        )
    }

    var duration: TimeInterval {
        switch content {
        case .loop(let buffer): return Double(buffer.frameLength) / buffer.format.sampleRate
        case .file(let file): return Double(file.length) / file.processingFormat.sampleRate
        case .stream(_, let duration): return duration
        }
    }

    /// Nil unless the whole file is on disk.
    var fileURL: URL? {
        if case .file(let file) = content { return file.url }
        return nil
    }

    var isLoop: Bool {
        if case .loop = content { return true }
        return false
    }
}

enum AudioSourceLoader {
    /// Opens the track off the main thread: rendering the chords and parsing a long MP3 both take time.
    /// A stream returns as soon as it can play, or with `isComplete` once all of it is on disk.
    static func load(_ track: Track, isComplete: Bool = false) async throws -> PlayableSource {
        switch track.source {
        case .testTone:
            return try await Task.detached(priority: .userInitiated) {
                guard let buffer = ChordSynthesizer.makeLoop() else { throw PlaybackError.unreadableSource }
                return PlayableSource(content: .loop(buffer), fileKind: nil)
            }.value
        case .file(let url):
            return try await open(url)
        case .stream(let location):
            return try await open(location, duration: track.duration, isComplete: isComplete)
        }
    }

    private static func open(_ url: URL) async throws -> PlayableSource {
        try await Task.detached(priority: .userInitiated) {
            guard let file = try? AVAudioFile(forReading: url), file.length > 0 else {
                throw PlaybackError.unreadableSource
            }
            return PlayableSource(content: .file(file), fileKind: url.pathExtension.uppercased())
        }.value
    }

    private static func open(
        _ location: StreamLocation,
        duration: TimeInterval,
        isComplete: Bool
    ) async throws -> PlayableSource {
        let cache = AudioStreamCache.shared
        if !isComplete, case .growing(let file) = try await cache.open(location),
           let decoder = try? await StreamDecoder.open(file) {
            return PlayableSource(
                content: .stream(decoder, duration: duration),
                fileKind: location.fileExtension.uppercased()
            )
        }

        // Core Audio cannot read every kind of file before its end has arrived.
        let url = try await cache.file(for: location)
        do {
            return try await open(url)
        } catch {
            // An error page of the server, for example. It must not stay in the cache.
            await cache.remove(location)
            throw error
        }
    }
}

extension AVAudioPCMBuffer {
    /// Copy of the buffer from `time` to its end, with a short fade-in so that starting in the
    /// middle of a wave does not click. Returns nil when `time` is at the start or out of range.
    func tail(from time: TimeInterval) -> AVAudioPCMBuffer? {
        let total = Int(frameLength)
        let start = Int(time * format.sampleRate)
        guard start > 0, start < total, let source = floatChannelData else { return nil }

        let count = total - start
        guard
            let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
            let target = copy.floatChannelData
        else { return nil }

        copy.frameLength = AVAudioFrameCount(count)
        let fade = min(count, Int(0.01 * format.sampleRate))
        for channel in 0..<Int(format.channelCount) {
            for index in 0..<count {
                let gain = index < fade ? Float(index) / Float(fade) : 1
                target[channel][index] = source[channel][start + index] * gain
            }
        }
        return copy
    }
}
