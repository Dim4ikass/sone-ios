import AudioToolbox
import AVFoundation

/// A player node with its own clock. Two of them can overlap.
@MainActor
final class PlaybackDeck {
    let node = AVAudioPlayerNode()
    let bus: AVAudioNodeBus
    fileprivate(set) var format: AVAudioFormat?
    /// For the time without a render clock: a moment of the wall clock and what the deck had played by then.
    private var anchor: (moment: TimeInterval, elapsed: TimeInterval) = (0, 0)
    private var pausedAt: TimeInterval?
    /// Seconds of the track in one second of the wall clock.
    fileprivate var rate = 1.0 {
        willSet { anchor = (ProcessInfo.processInfo.systemUptime, elapsed) }
    }

    init(bus: AVAudioNodeBus) {
        self.bus = bus
    }

    func play() {
        node.play()
        anchor = (ProcessInfo.processInfo.systemUptime, pausedAt ?? 0)
        pausedAt = nil
    }

    /// Keep the scheduled file segment or PCM buffers and freeze the backup clock.
    func pause() {
        pausedAt = elapsed
        node.pause()
    }

    /// Starts at the moment when the clock of another deck shows `time`. The audio hardware keeps the
    /// appointment, so a busy main thread cannot shift it. Only for the original speed.
    func play(when other: PlaybackDeck, shows time: TimeInterval) {
        guard let now = other.renderedTime, now.moment.isHostTimeValid, time - now.elapsed > 0.02 else {
            play()
            return
        }
        let delay = time - now.elapsed
        node.play(at: AVAudioTime(hostTime: now.moment.hostTime + AVAudioTime.hostTime(forSeconds: delay)))
        anchor = (ProcessInfo.processInfo.systemUptime + delay, 0)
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
        pausedAt = nil
        if format != nil { node.stop() }
    }

    /// Seconds of the track since the start, at any speed. The render clock is exact, but it is gone once the engine has been
    /// stopped by the system. The wall clock covers that case.
    var elapsed: TimeInterval {
        if let pausedAt { return pausedAt }
        return max(0, renderedTime?.elapsed ?? anchor.elapsed + (ProcessInfo.processInfo.systemUptime - anchor.moment) * rate)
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
///             ├─ mixer ── speed ── equalizer with preamp ── peak limiter ── main mixer ── output
///     deck 1 ─┘
///
/// The speed is behind the mixer, so the clocks of the decks count the time of the tracks and not the time of the
/// listener. It has two units, for a kept and for a changed pitch. Only one works at a time, and none at speed 1.
///
/// Loudness gains and fades are deck volumes. As on Windows they come before the limiter, so
/// that no boost can clip and overlapping tracks keep their own gains.
@MainActor
final class AudioGraph {
    private(set) var decks: [PlaybackDeck] = []

    private var engine = AVAudioEngine()
    private var mixer = AVAudioMixerNode()
    private var timePitch = AVAudioUnitTimePitch()
    private var varispeed = AVAudioUnitVarispeed()
    private var equalizer = AVAudioUnitEQ(numberOfBands: EqualizerCurve.frequencies.count)
    private var limiter = AudioGraph.makeLimiter()
    private var curve = EqualizerCurve.flat
    private var speed = PlaybackSpeed()
    private var listeners = Set<UUID>()
    private(set) var signal: SignalEnvelope?

    func observeSignal(_ id: UUID, active: Bool) {
        if active { listeners.insert(id) } else { listeners.remove(id) }
        updateSignalTap()
    }

    private func updateSignalTap() {
        let needed = isWired && !listeners.isEmpty
        if needed && signal == nil {
            let meter = SignalEnvelope()
            meter.attach(to: limiter)
            signal = meter
        } else if !needed && signal != nil {
            limiter.removeTap(onBus: 0)
            signal = nil
        }
    }

    private var isWired = false

    init() {
        attachNodes()
    }

    var isRunning: Bool { engine.isRunning }

    func stop() {
        engine.stop()
    }

    /// Needed when the audio hardware changes. All decks are new afterwards.
    func rebuild() {
        decks.forEach { $0.halt() }
        isWired = false
        updateSignalTap()
        engine.stop()
        engine = AVAudioEngine()
        mixer = AVAudioMixerNode()
        timePitch = AVAudioUnitTimePitch()
        varispeed = AVAudioUnitVarispeed()
        equalizer = AVAudioUnitEQ(numberOfBands: EqualizerCurve.frequencies.count)
        limiter = AudioGraph.makeLimiter()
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

    func apply(_ speed: PlaybackSpeed) {
        self.speed = speed
        let isOriginal = speed.rate == 1
        timePitch.rate = Float(speed.changesPitch ? 1 : speed.rate)
        timePitch.bypass = isOriginal || speed.changesPitch
        varispeed.rate = Float(speed.changesPitch ? speed.rate : 1)
        varispeed.bypass = isOriginal || !speed.changesPitch
        for deck in decks { deck.rate = speed.rate }
    }

    // MARK: - Construction

    private func attachNodes() {
        decks = [PlaybackDeck(bus: 0), PlaybackDeck(bus: 1)]
        for deck in decks { engine.attach(deck.node) }
        engine.attach(mixer)
        engine.attach(timePitch)
        engine.attach(varispeed)
        engine.attach(equalizer)
        engine.attach(limiter)
    }

    private func wire(sampleRate: Double) throws {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            throw PlaybackError.engine
        }
        engine.connect(mixer, to: timePitch, format: format)
        engine.connect(timePitch, to: varispeed, format: format)
        engine.connect(varispeed, to: equalizer, format: format)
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
        apply(speed)
        isWired = true
        updateSignalTap()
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
