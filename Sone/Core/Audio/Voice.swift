import AVFoundation

/// A track that is opened and ready to play.
@MainActor
final class LoadedTrack {
    let track: Track
    let source: PlayableSource
    /// Loudness gain in dB. Nil as long as the track has not been measured.
    var gain: Double?

    init(track: Track, source: PlayableSource, gain: Double?) {
        self.track = track
        self.source = source
        self.gain = gain
    }
}

/// A track that sounds on a deck, or is lined up to do so.
@MainActor
final class Voice {
    let item: LoadedTrack
    let deck: PlaybackDeck
    /// Track position at which the voice starts.
    let start: TimeInterval
    /// Deck clock at that moment. Above 0 when the track is lined up behind another one.
    let origin: TimeInterval
    /// Loudness factor, glides towards the gain of the track.
    var level: Double

    init(_ item: LoadedTrack, on deck: PlaybackDeck, start: TimeInterval, origin: TimeInterval = 0, level: Double) {
        self.item = item
        self.deck = deck
        self.start = start
        self.origin = origin
        self.level = level
    }

    /// Track position in seconds.
    var position: TimeInterval { start + max(0, deck.elapsed - origin) }

    var duration: TimeInterval { item.source.duration }

    /// Hands the audio to the deck. `onEnd` is called on any thread when the last sample has been heard.
    func schedule(onEnd: @escaping @Sendable () -> Void) {
        let node = deck.node
        switch item.source.content {
        case .file(let file):
            Self.segments(length: file.length, from: start * file.processingFormat.sampleRate) { offset, count, last in
                node.scheduleSegment(
                    file, startingFrame: offset, frameCount: count, at: nil, completionCallbackType: .dataPlayedBack
                ) { _ in if last { onEnd() } }
            }

        case .stream(let decoder, _):
            // The engine watches `decoder.progress`, which also tells a slow network from the end.
            decoder.start(on: node)
        }
    }

    /// File positions are 64-bit, but each player node segment has a 32-bit frame count.
    nonisolated static func segments(
        length: AVAudioFramePosition, from frame: Double,
        enqueue: (AVAudioFramePosition, AVAudioFrameCount, Bool) -> Void
    ) {
        guard length > 0 else { return }
        let requested = AVAudioFramePosition(exactly: frame.rounded(.towardZero)) ?? 0
        var offset = min(max(0, requested), length - 1)
        while offset < length {
            let count = AVAudioFrameCount(clamping: length - offset)
            let next = offset + AVAudioFramePosition(count)
            enqueue(offset, count, next == length)
            offset = next
        }
    }

    /// Stops the sound and releases the audio.
    func halt() {
        if case .stream(let decoder, _) = item.source.content { decoder.halt() }
        deck.halt()
    }
}

/// How long a track was listened to between its start and the next track.
struct ListeningSession {
    let track: Track
    let startedAt: Date
    var seconds: TimeInterval = 0
}
