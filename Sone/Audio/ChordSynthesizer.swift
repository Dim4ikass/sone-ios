import AVFoundation

/// Renders a soft pad of four chords. The loop starts and ends in silence, so it repeats
/// without a click.
enum ChordSynthesizer {
    static let sampleRate: Double = 48_000
    static let loopDuration: TimeInterval = chordLength * Double(chords.count)

    private static let chordLength: TimeInterval = 4
    private static let crossfade: TimeInterval = 1.2
    private static let peakLevel: Float = 0.5

    /// MIDI notes: Cmaj9, Am9, Fmaj9, G6/9.
    private static let chords: [[Int]] = [
        [48, 55, 59, 62, 64],
        [45, 55, 59, 60, 64],
        [53, 57, 60, 64, 67],
        [55, 59, 62, 64, 69]
    ]

    /// Harmonic number and level. Few and quiet overtones keep the timbre soft.
    private static let partials: [(harmonic: Double, level: Double)] = [(1, 1), (2, 0.22), (3, 0.07)]

    static func makeLoop() -> AVAudioPCMBuffer? {
        let left = renderChannel(detune: 0.9992)
        let right = renderChannel(detune: 1.0008)
        let frameCount = AVAudioFrameCount(left.count)

        guard
            let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
            let channels = buffer.floatChannelData
        else { return nil }

        buffer.frameLength = frameCount
        for index in 0..<left.count {
            channels[0][index] = left[index]
            channels[1][index] = right[index]
        }
        return buffer
    }

    /// The two channels are slightly detuned against each other, which widens the stereo image.
    static func renderChannel(detune: Double) -> [Float] {
        let frameCount = Int(loopDuration * sampleRate)
        var output = [Float](repeating: 0, count: frameCount)

        for (chordIndex, notes) in chords.enumerated() {
            let isLast = chordIndex == chords.count - 1
            let start = Int(Double(chordIndex) * chordLength * sampleRate)
            let length = Int((isLast ? chordLength : chordLength + crossfade) * sampleRate)
            let envelope = makeEnvelope(length: length)

            for note in notes {
                let octaves = Double(note - 69) / 12
                let frequency: Double = 440 * exp2(octaves) * detune
                for partial in partials {
                    addSine(
                        frequency: frequency * partial.harmonic,
                        level: partial.level,
                        envelope: envelope,
                        to: &output,
                        at: start
                    )
                }
            }
        }

        let peak = output.reduce(Float(0)) { max($0, abs($1)) }
        guard peak > 0 else { return output }
        let gain = peakLevel / peak
        return output.map { $0 * gain }
    }

    private static func makeEnvelope(length: Int) -> [Double] {
        let fade = Int(crossfade * sampleRate)
        return (0..<length).map { index in
            let edge = min(index, length - 1 - index)
            guard edge < fade else { return 1 }
            let phase = Double(edge) / Double(fade) * .pi / 2
            return sin(phase) * sin(phase)
        }
    }

    /// Advances the sine by rotating a unit vector. Calling `sin` for every sample is far slower.
    private static func addSine(
        frequency: Double,
        level: Double,
        envelope: [Double],
        to output: inout [Float],
        at start: Int
    ) {
        let step = 2 * Double.pi * frequency / sampleRate
        let stepSine = sin(step)
        let stepCosine = cos(step)
        var sine = 0.0
        var cosine = 1.0

        for index in 0..<min(envelope.count, output.count - start) {
            output[start + index] += Float(sine * level * envelope[index])
            let nextSine = sine * stepCosine + cosine * stepSine
            cosine = cosine * stepCosine - sine * stepSine
            sine = nextSine
        }
    }
}
