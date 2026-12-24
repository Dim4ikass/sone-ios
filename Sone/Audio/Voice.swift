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

    /// Track position in seconds. Runs on in a loop.
    var position: TimeInterval { start + max(0, deck.elapsed - origin) }

    var duration: TimeInterval { item.source.duration }

    /// Hands the audio to the deck. `onEnd` is called on any thread when the last sample has been heard.
    func schedule(onEnd: @escaping @Sendable () -> Void) {
        let node = deck.node
        switch item.source.content {
        case .loop(let buffer):
            if let tail = buffer.tail(from: start) {
                node.scheduleBuffer(tail, at: nil, options: [], completionHandler: nil)
            }
            node.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)

        case .file(let file):
            let frame = AVAudioFramePosition(start * file.processingFormat.sampleRate)
            let startFrame = min(max(0, frame), file.length - 1)
            node.scheduleSegment(
                file,
                startingFrame: startFrame,
                frameCount: AVAudioFrameCount(file.length - startFrame),
                at: nil,
                completionCallbackType: .dataPlayedBack
            ) { _ in onEnd() }

        case .stream(let decoder, _):
            // The engine watches `decoder.progress`, which also tells a slow network from the end.
            decoder.start(on: node)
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
