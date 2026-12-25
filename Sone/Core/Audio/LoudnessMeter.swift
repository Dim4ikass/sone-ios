import AVFoundation

/// Finds the gain that brings a track to the common level. The way to measure is the one of Sone for Windows 1.0.0, see
/// `audio/loudness.rs` there. The level itself is higher here, so the gains of both versions must not be mixed.
enum LoudnessMeter {
    /// Average RMS level in dBFS that every track is moved to. A new value makes `LibraryDatabase` forget all gains.
    static let targetLevel = -14.0
    /// No sample may be louder than this after the gain, in dBFS.
    private static let ceiling = -0.5
    /// Quiet recordings get at most 6 dB, so tape hiss and room noise stay in the background.
    private static let gainRange: ClosedRange<Double> = -12...6
    private static let silence = -50.0
    private static let windowCount = 8
    private static let windowLength = 3.0
    private static let blockLength = 0.4

    /// The stored gain in dB. Measures the file and stores the result if there is none yet.
    static func gain(of track: Track, at url: URL) async -> Double {
        if let known = await storedGain(of: track) { return known }
        let measured = await Task.detached(priority: .utility) { try? measure(url) }.value
        guard let gain = measured else { return 0 }
        // Losing the value only costs another measurement.
        try? await LibraryDatabase.shared.saveLoudness(gain, of: track.id)
        return gain
    }

    static func storedGain(of track: Track) async -> Double? {
        try? await LibraryDatabase.shared.loudness(of: track.id)
    }

    /// Decodes a few short windows. Only one block of 0.4 s is in memory at a time.
    private static func measure(_ url: URL) throws -> Double {
        let file = try AVAudioFile(forReading: url)
        let rate = file.processingFormat.sampleRate
        let capacity = AVAudioFrameCount(rate * blockLength)
        guard capacity > 0, let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: capacity)
        else { throw PlaybackError.unreadableSource }

        let isLong = Double(file.length) > rate * windowLength * Double(windowCount) * 2
        // A short file is read from start to end instead.
        let blocksPerWindow = Int((isLong ? windowLength : windowLength * 2) / blockLength)
        var blocks: [Double] = []
        var peak: Float = 0

        for window in 0..<windowCount {
            if isLong {
                let center = (Double(window) + 0.5) / Double(windowCount)
                file.framePosition = AVAudioFramePosition(Double(file.length) * center)
            }
            for _ in 0..<blocksPerWindow where file.framePosition < file.length {
                try file.read(into: buffer, frameCount: capacity)
                guard buffer.frameLength > 0, let channels = buffer.floatChannelData else { break }
                var sum = 0.0
                for channel in 0..<Int(buffer.format.channelCount) {
                    for sample in UnsafeBufferPointer(start: channels[channel], count: Int(buffer.frameLength)) {
                        sum += Double(sample) * Double(sample)
                        peak = max(peak, abs(sample))
                    }
                }
                blocks.append(sum / Double(Int(buffer.frameLength) * Int(buffer.format.channelCount)))
            }
        }
        return gain(blocks: blocks, peak: Double(peak))
    }

    /// `blocks` are mean squares. Pauses and quiet intros must not count, so the average is gated
    /// twice, the same idea as in EBU R128.
    static func gain(blocks: [Double], peak: Double) -> Double {
        func average(above floor: Double) -> Double? {
            let loud = blocks.filter { $0.isFinite && decibels($0) > floor }
            return loud.isEmpty ? nil : decibels(loud.reduce(0, +) / Double(loud.count))
        }
        guard let first = average(above: silence), let level = average(above: max(first - 10, silence))
        else { return 0 }
        let wanted = (targetLevel - level).clamped(to: gainRange)
        // The peaks decide in the end, so that no gain ever leans on the limiter.
        let headroom = ceiling - 20 * log10(max(peak, 1e-6))
        return max(min(wanted, headroom), gainRange.lowerBound)
    }

    private static func decibels(_ power: Double) -> Double {
        10 * log10(max(power, 1e-12))
    }
}
