import AVFoundation
import Combine
import UIKit

/// Plays live streams of radio stations with `AVPlayer`, apart from `AudioEngineManager`.
///
/// Live means that there is nothing to go back to: a pause ends the connection, and playing on starts a new one.
/// `AppContainer` takes care that never both players sound.
@MainActor
final class LiveRadioPlayer: ObservableObject {
    enum State: Equatable {
        case idle, connecting, playing, paused
        /// Another app or a call took the audio session.
        case interrupted
        case failed
    }

    /// Nil while no radio is on. A station that is paused is still on.
    @Published private(set) var station: RadioStation? { didSet { onChange?() } }
    @Published private(set) var state = State.idle { didSet { if state != oldValue { onChange?() } } }
    @Published private(set) var artwork: UIImage? { didSet { onChange?() } }

    /// Called right before a station starts.
    var onWillPlay: (() -> Void)?
    /// Takes the audio session.
    var activate: (() throws -> Void)?
    var onChange: (() -> Void)?

    private var player: AVPlayer?
    private var observers = Set<AnyCancellable>()
    private var artworkTask: Task<Void, Never>?
    /// Waits for the sound, or for the next attempt.
    private var timer: Task<Void, Never>?
    private var attempts = 0
    private var playingSince: Date?

    private static let maxAttempts = 4
    /// Longer than any station needs to fill the buffer.
    private static let patience: Duration = .seconds(15)

    var isActive: Bool { state == .playing || state == .connecting }

    // MARK: - Commands

    func play(_ station: RadioStation) {
        guard station.id != self.station?.id else { return isActive ? pause() : resume() }
        disconnect()
        state = .connecting
        // Not the logo of the previous station under the name of this one.
        artwork = nil
        self.station = station
        loadArtwork(of: station)
        begin()
    }

    /// Shows the station of the last launch, paused and without a connection.
    func restore(_ station: RadioStation) {
        guard self.station == nil else { return }
        state = .paused
        self.station = station
        loadArtwork(of: station)
    }

    func togglePlayPause() {
        if isActive { pause() } else { resume() }
    }

    func resume() {
        guard station != nil, !isActive else { return }
        begin()
    }

    func pause() {
        guard station != nil, state != .paused else { return }
        disconnect()
        state = .paused
    }

    /// The radio is off, and the player shows the tracks again.
    func stop() {
        guard station != nil else { return }
        artworkTask?.cancel()
        disconnect()
        state = .idle
        artwork = nil
        station = nil
    }

    func handle(_ event: AudioSessionController.Event) {
        switch event {
        case .interruptionBegan:
            guard isActive else { return }
            disconnect()
            state = .interrupted
        case .interruptionEnded(let shouldResume):
            guard state == .interrupted else { return }
            if shouldResume { resume() } else { pause() }
        case .outputLost:
            pause()
        case .servicesReset:
            pause()
            player = nil
        case .outputChanged, .engineConfigurationChanged:
            break
        }
    }

    // MARK: - Connection

    private func begin() {
        onWillPlay?()
        attempts = 0
        connect()
    }

    private func connect() {
        guard let station else { return }
        disconnect()
        state = .connecting
        do {
            try activate?()
        } catch {
            state = .failed
            return
        }
        let player = self.player ?? AVPlayer()
        self.player = player
        // Only sound: AirPlay goes through the audio session like the tracks do.
        player.allowsExternalPlayback = false
        let item = AVPlayerItem(url: station.stream)
        observe(item, in: player)
        player.replaceCurrentItem(with: item)
        player.play()
        waitForSound()
    }

    private func disconnect() {
        timer?.cancel()
        timer = nil
        observers = []
        player?.pause()
        player?.replaceCurrentItem(with: nil)
    }

    private func observe(_ item: AVPlayerItem, in player: AVPlayer) {
        player.publisher(for: \.timeControlStatus)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in self?.show(status) }
            .store(in: &observers)
        item.publisher(for: \.status)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in if status == .failed { self?.reconnect() } }
            .store(in: &observers)
        // A live stream has no end. When it comes, the server has closed the connection.
        for name in [AVPlayerItem.failedToPlayToEndTimeNotification, AVPlayerItem.didPlayToEndTimeNotification] {
            NotificationCenter.default.publisher(for: name, object: item)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.reconnect() }
                .store(in: &observers)
        }
    }

    private func show(_ status: AVPlayer.TimeControlStatus) {
        switch status {
        case .playing:
            timer?.cancel()
            playingSince = Date()
            state = .playing
        case .waitingToPlayAtSpecifiedRate where state == .playing:
            // The network is too slow. Usually the player goes on by itself.
            state = .connecting
            waitForSound()
        default:
            break
        }
    }

    private func waitForSound() {
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(for: Self.patience)
            guard !Task.isCancelled else { return }
            self?.reconnect()
        }
    }

    /// Tries again a few times, a little later every time.
    private func reconnect() {
        guard isActive else { return }
        disconnect()
        // Whoever has played for a while deserves all attempts again.
        if let since = playingSince, Date().timeIntervalSince(since) > 30 { attempts = 0 }
        playingSince = nil
        attempts += 1
        guard attempts <= Self.maxAttempts else {
            DiagnosticLog.shared.add(.error, .radio, "no sound after \(Self.maxAttempts) attempts")
            state = .failed
            return
        }
        state = .connecting
        let delay = Duration.seconds(attempts)
        timer = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.connect()
        }
    }

    private func loadArtwork(of station: RadioStation) {
        artworkTask?.cancel()
        // Something to show at once, until the sharp one was read.
        artwork = StationLogos.cached(station, .full)
        artworkTask = Task { [weak self] in
            let image = await StationLogos.load(station, .full)
            guard !Task.isCancelled, let image else { return }
            self?.artwork = image
        }
    }
}
