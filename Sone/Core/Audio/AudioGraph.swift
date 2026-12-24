import AudioToolbox
import AVFoundation

/// A player node with its own clock. Two of them can overlap.
@MainActor
final class PlaybackDeck {
    let node = AVAudioPlayerNode()
    let bus: AVAudioNodeBus
    fileprivate(set) var format: AVAudioFormat?
    private var startedAt: TimeInterval = 0

    init(bus: AVAudioNodeBus) {
        self.bus = bus
    }

    func play() {
        node.play()
        startedAt = ProcessInfo.processInfo.systemUptime
    }

    /// Starts at the moment when the clock of another deck shows `time`. The audio hardware keeps the
    /// appointment, so a busy main thread cannot shift it.
    func play(when other: PlaybackDeck, shows time: TimeInterval) {
        guard let now = other.renderedTime, now.moment.isHostTimeValid, time - now.elapsed > 0.02 else {
            play()
            return
        }
        let delay = time - now.elapsed
        node.play(at: AVAudioTime(hostTime: now.moment.hostTime + AVAudioTime.hostTime(forSeconds: delay)))
        startedAt = ProcessInfo.processInfo.systemUptime + delay
    }

    /// Volume as a factor, up to 6 dB above the original.
    var volume: Double {
        get { Double(node.volume) / Self.reserve }
        set { node.volume = Float(newValue * Self.reserve) }
    }

    /// A player volume ends at 1, but the loudness gain of a quiet track goes further. All decks
    /// therefore play 6 dB lower and the equalizer adds them again. Nothing clips in between.
    fileprivate static let reserveDecibels = 6.0
    private static let reserve = pow(10, -reserveDecibels / 20)

    /// Empties the node, which also releases its files and buffers.
    func halt() {
        if format != nil { node.stop() }
    }

    /// Seconds since the start. The render clock is exact, but it is gone once the engine has been
    /// stopped by the system. The wall clock covers that case.
    var elapsed: TimeInterval {
        max(0, renderedTime?.elapsed ?? ProcessInfo.processInfo.systemUptime - startedAt)
    }

    private var renderedTime: (moment: AVAudioTime, elapsed: TimeInterval)? {
        guard let moment = node.lastRenderTime, moment.isSampleTimeValid,
              let time = node.playerTime(forNodeTime: moment), time.isSampleTimeValid, time.sampleRate > 0
        else { return nil }
        return (moment, Double(time.sampleTime) / time.sampleRate)
    }
}

/// The audio units and their connections:
///
///     deck 0 ─┐
///             ├─ mixer ── equalizer with preamp ── peak limiter ── main mixer ── output
///     deck 1 ─┘
///
/// Loudness gains and fades are deck volumes. As on Windows they come before the limiter, so
/// that no boost can clip and overlapping tracks keep their own gains.
@MainActor
final class AudioGraph {
    private(set) var decks: [PlaybackDeck] = []

    private var engine = AVAudioEngine()
    private var mixer = AVAudioMixerNode()
    private var equalizer = AVAudioUnitEQ(numberOfBands: EqualizerCurve.frequencies.count)
    private var limiter = AudioGraph.makeLimiter()
    private var curve = EqualizerCurve.flat
    private var isWired = false

    init() {
        attachNodes()
    }

    var isRunning: Bool { engine.isRunning }

    /// Needed when the audio hardware changes. All decks are new afterwards.
    func rebuild() {
        decks.forEach { $0.halt() }
        engine.stop()
        engine = AVAudioEngine()
        mixer = AVAudioMixerNode()
        equalizer = AVAudioUnitEQ(numberOfBands: EqualizerCurve.frequencies.count)
        limiter = AudioGraph.makeLimiter()
        isWired = false
        attachNodes()
    }

    func start(sampleRate: Double) throws {
        if !isWired { try wire(sampleRate: sampleRate > 0 ? sampleRate : 48_000) }
        guard !engine.isRunning else { return }
        engine.prepare()
        try engine.start()
    }

    /// Releases the audio hardware, a silent running engine would drain the battery.
    func pause() {
        engine.pause()
    }

    /// Prefers a deck that already has the format.
    func deck(for format: AVAudioFormat) -> PlaybackDeck {
        decks.first { $0.format == format } ?? decks[0]
    }

    func deck(besides other: PlaybackDeck) -> PlaybackDeck {
        decks.first { $0 !== other } ?? decks[0]
    }

    /// The mixer converts the sample rate. Everything in front of it may change while the engine runs.
    func connect(_ deck: PlaybackDeck, format: AVAudioFormat) {
        guard deck.format != format else { return }
        deck.halt()
        if deck.format != nil { engine.disconnectNodeOutput(deck.node) }
        engine.connect(deck.node, to: mixer, fromBus: 0, toBus: deck.bus, format: format)
        deck.format = format
    }

    func apply(_ curve: EqualizerCurve) {
        self.curve = curve
        for (band, gain) in zip(equalizer.bands, curve.bands) {
            band.gain = Float(gain)
        }
        equalizer.globalGain = Float(curve.preamp + PlaybackDeck.reserveDecibels)
    }

    // MARK: - Construction

    private func attachNodes() {
        decks = [PlaybackDeck(bus: 0), PlaybackDeck(bus: 1)]
        for deck in decks { engine.attach(deck.node) }
        engine.attach(mixer)
        engine.attach(equalizer)
        engine.attach(limiter)
    }

    private func wire(sampleRate: Double) throws {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            throw PlaybackError.engine
        }
        engine.connect(mixer, to: equalizer, format: format)
        engine.connect(equalizer, to: limiter, format: format)
        engine.connect(limiter, to: engine.mainMixerNode, format: format)

        for (index, band) in equalizer.bands.enumerated() {
            let isFirst = index == 0
            let isLast = index == equalizer.bands.count - 1
            band.filterType = isFirst ? .lowShelf : (isLast ? .highShelf : .parametric)
            // Telephone-grade outputs cannot reproduce the upper bands.
            band.frequency = Float(min(EqualizerCurve.frequencies[index], sampleRate * 0.45))
            band.bandwidth = 1
            band.bypass = false
        }
        apply(curve)
        isWired = true
    }

    /// Apple's look-ahead limiter. Below full scale it changes nothing.
    private static func makeLimiter() -> AVAudioUnitEffect {
        let effect = AVAudioUnitEffect(
            audioComponentDescription: AudioComponentDescription(
                componentType: kAudioUnitType_Effect,
                componentSubType: kAudioUnitSubType_PeakLimiter,
                componentManufacturer: kAudioUnitManufacturer_Apple,
                componentFlags: 0,
                componentFlagsMask: 0
            )
        )
        // The slowest release that the unit allows, so that the gain does not follow single bass waves.
        AudioUnitSetParameter(effect.audioUnit, kLimiterParam_AttackTime, kAudioUnitScope_Global, 0, 0.012, 0)
        AudioUnitSetParameter(effect.audioUnit, kLimiterParam_DecayTime, kAudioUnitScope_Global, 0, 0.06, 0)
        return effect
    }
}
