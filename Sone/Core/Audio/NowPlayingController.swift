import MediaPlayer
import UIKit

/// Lock screen, Control Center and headphone buttons.
@MainActor
final class NowPlayingController {
    enum Command {
        case play
        case pause
        case stop
        case togglePlayPause
        case next
        case previous
        case seek(TimeInterval)
        case setRepeat(RepeatMode)
        case setShuffle(Bool)
    }

    struct Item {
        let id: String
        let presentation: TrackPresentation
        let duration: TimeInterval
        let elapsed: TimeInterval
        /// 0 while the track rests, otherwise `speed`.
        let rate: Double
        let speed: Double
        let canSkipForward: Bool
        let shuffle: ShuffleMode
        let repeatMode: RepeatMode
    }

    /// A station that is on the air. It has no length and no neighbors.
    struct Broadcast {
        let title: String
        let subtitle: String
        let artwork: UIImage
        let isPlaying: Bool
    }

    var onCommand: ((Command) -> Void)?
    enum Feedback { case favorite, hide }
    var onFeedback: ((Feedback, Bool) async -> Void)?
    var onFeedbackRefresh: (() -> Void)?
    private(set) var trackID: String?
    /// Gets the commands instead while a station plays.
    var onBroadcastCommand: ((Command) -> Void)?

    /// The tracks have to wait: a station has the lock screen.
    private(set) var isBroadcast = false

    private let commandCenter = MPRemoteCommandCenter.shared()
    private let infoCenter = MPNowPlayingInfoCenter.default()
    /// Made again when the cover of a track arrives from the internet.
    private var artwork: (image: UIImage, value: MPMediaItemArtwork)?

    init() {
        registerFeedback(commandCenter.likeCommand, action: .favorite)
        registerFeedback(commandCenter.dislikeCommand, action: .hide)
        register(commandCenter.playCommand) { _ in .play }
        register(commandCenter.pauseCommand) { _ in .pause }
        register(commandCenter.stopCommand) { _ in .stop }
        register(commandCenter.togglePlayPauseCommand) { _ in .togglePlayPause }
        register(commandCenter.nextTrackCommand) { _ in .next }
        register(commandCenter.previousTrackCommand) { _ in .previous }
        register(commandCenter.changePlaybackPositionCommand) { event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return nil }
            return .seek(event.positionTime)
        }
        register(commandCenter.changeRepeatModeCommand) { event in
            guard let event = event as? MPChangeRepeatModeCommandEvent else { return nil }
            switch event.repeatType {
            case .one: return .setRepeat(.one)
            case .all: return .setRepeat(.all)
            default: return .setRepeat(.off)
            }
        }
        register(commandCenter.changeShuffleModeCommand) { event in
            guard let event = event as? MPChangeShuffleModeCommandEvent else { return nil }
            return .setShuffle(event.shuffleType != .off)
        }
    }

    func update(_ item: Item) {
        guard !isBroadcast else { return }
        trackID = item.id
        onFeedbackRefresh?()
        show(item.presentation.artwork)

        var info: [String: Any] = [
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPMediaItemPropertyTitle: item.presentation.title,
            MPMediaItemPropertyArtist: item.presentation.artist,
            MPMediaItemPropertyPlaybackDuration: item.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: item.elapsed,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: item.speed,
            MPNowPlayingInfoPropertyPlaybackRate: item.rate
        ]
        info[MPMediaItemPropertyArtwork] = artwork?.value
        infoCenter.nowPlayingInfo = info
        commandCenter.nextTrackCommand.isEnabled = item.canSkipForward
        commandCenter.changeShuffleModeCommand.currentShuffleType = item.shuffle == .off ? .off : .items
        switch item.repeatMode {
        case .off: commandCenter.changeRepeatModeCommand.currentRepeatType = .off
        case .all: commandCenter.changeRepeatModeCommand.currentRepeatType = .all
        case .one: commandCenter.changeRepeatModeCommand.currentRepeatType = .one
        }
    }

    func update(_ broadcast: Broadcast) {
        isBroadcast = true
        clearFeedback()
        setTrackCommands(false)
        show(broadcast.artwork)
        var info: [String: Any] = [
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPMediaItemPropertyTitle: broadcast.title,
            MPMediaItemPropertyArtist: broadcast.subtitle,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyPlaybackRate: broadcast.isPlaying ? 1.0 : 0.0
        ]
        info[MPMediaItemPropertyArtwork] = artwork?.value
        infoCenter.nowPlayingInfo = info
    }

    /// The lock screen is empty until the next `update` of a track.
    func endBroadcast() {
        guard isBroadcast else { return }
        isBroadcast = false
        setTrackCommands(true)
        clear()
    }

    func clear() {
        guard !isBroadcast else { return }
        clearFeedback()
        artwork = nil
        infoCenter.nowPlayingInfo = nil
    }

    func setFeedback(_ action: Feedback, active: Bool, title: String, enabled: Bool = true) {
        guard trackID != nil, !isBroadcast else { return }
        let command = action == .favorite ? commandCenter.likeCommand : commandCenter.dislikeCommand
        command.localizedTitle = title
        command.localizedShortTitle = title
        command.isActive = active
        command.isEnabled = enabled
    }

    private func clearFeedback() {
        trackID = nil
        for command in [commandCenter.likeCommand, commandCenter.dislikeCommand] {
            command.isEnabled = false
            command.isActive = false
        }
    }

    private func registerFeedback(_ command: MPFeedbackCommand, action: Feedback) {
        command.isEnabled = false
        command.addTarget { [weak self] event in
            guard let feedback = event as? MPFeedbackCommandEvent else { return .commandFailed }
            let enabled = !feedback.isNegative
            Task { @MainActor [weak self] in
                guard let self, self.trackID != nil, !self.isBroadcast else { return }
                await self.onFeedback?(action, enabled)
            }
            return .success
        }
    }

    private func show(_ image: UIImage) {
        guard artwork?.image !== image else { return }
        artwork = (image, Self.makeArtwork(image))
    }

    /// What makes no sense for a station.
    private func setTrackCommands(_ isEnabled: Bool) {
        let commands: [MPRemoteCommand] = [
            commandCenter.nextTrackCommand, commandCenter.previousTrackCommand, commandCenter.changePlaybackPositionCommand,
            commandCenter.changeRepeatModeCommand, commandCenter.changeShuffleModeCommand
        ]
        for command in commands { command.isEnabled = isEnabled }
    }

    private func register(
        _ remoteCommand: MPRemoteCommand,
        makeCommand: @escaping (MPRemoteCommandEvent) -> Command?
    ) {
        remoteCommand.isEnabled = true
        remoteCommand.addTarget { [weak self] event in
            guard let command = makeCommand(event) else { return .commandFailed }
            Task { @MainActor [weak self] in
                guard let self else { return }
                (isBroadcast ? onBroadcastCommand : onCommand)?(command)
            }
            return .success
        }
    }

    /// The system calls the request handler on its own queue, so it must not belong to the main actor.
    nonisolated private static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
