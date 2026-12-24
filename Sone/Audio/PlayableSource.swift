import AVFoundation

/// Audio that the engine can schedule right away.
///
/// `@unchecked Sendable`: it is created on a background task and used only on the main actor after that.
final class PlayableSource: @unchecked Sendable {
    enum Content {
        case loop(AVAudioPCMBuffer)
        case file(AVAudioFile)
    }

    let content: Content
    let info: SourceInfo

    init(content: Content, fileKind: String?) {
        self.content = content
        let format: AVAudioFormat
        switch content {
        case .loop(let buffer): format = buffer.format
        case .file(let file): format = file.processingFormat
        }
        info = SourceInfo(
            fileKind: fileKind,
            sampleRate: format.sampleRate,
            channelCount: Int(format.channelCount)
        )
    }

    var format: AVAudioFormat {
        switch content {
        case .loop(let buffer): return buffer.format
        case .file(let file): return file.processingFormat
        }
    }

    var duration: TimeInterval {
        switch content {
        case .loop(let buffer): return Double(buffer.frameLength) / buffer.format.sampleRate
        case .file(let file): return Double(file.length) / file.processingFormat.sampleRate
        }
    }

    var isLoop: Bool {
        if case .loop = content { return true }
        return false
    }
}

enum AudioSourceLoader {
    private static let testLoop = ChordSynthesizer.makeLoop()

    /// Opens the track off the main thread: rendering the chords and parsing a long MP3 both take time.
    static func load(_ track: Track) async throws -> PlayableSource {
        let source = track.source
        return try await Task.detached(priority: .userInitiated) {
            try makeSource(from: source)
        }.value
    }

    private static func makeSource(from source: Track.Source) throws -> PlayableSource {
        switch source {
        case .testTone:
            guard let buffer = testLoop else { throw PlaybackError.unreadableSource }
            return PlayableSource(content: .loop(buffer), fileKind: nil)
        case .file(let url):
            guard let file = try? AVAudioFile(forReading: url), file.length > 0 else {
                throw PlaybackError.unreadableSource
            }
            return PlayableSource(content: .file(file), fileKind: url.pathExtension.uppercased())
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
