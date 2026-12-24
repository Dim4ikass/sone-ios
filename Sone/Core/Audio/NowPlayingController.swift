import MediaPlayer
import UIKit

/// Lock screen, Control Center and headphone buttons.
@MainActor
final class NowPlayingController {
    enum Command {
        case play
        case pause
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
        let isPlaying: Bool
        let canSkipForward: Bool
        let shuffle: ShuffleMode
        let repeatMode: RepeatMode
    }

    var onCommand: ((Command) -> Void)?

    private let commandCenter = MPRemoteCommandCenter.shared()
    private let infoCenter = MPNowPlayingInfoCenter.default()
    /// Made again when the cover of a track arrives from the internet.
    private var artwork: (image: UIImage, value: MPMediaItemArtwork)?

    init() {
        register(commandCenter.playCommand) { _ in .play }
        register(commandCenter.pauseCommand) { _ in .pause }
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
        let image = item.presentation.artwork
        if artwork?.image !== image {
            artwork = (image, Self.makeArtwork(image))
        }

        var info: [String: Any] = [
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPMediaItemPropertyTitle: item.presentation.title,
            MPMediaItemPropertyArtist: item.presentation.artist,
            MPMediaItemPropertyPlaybackDuration: item.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: item.elapsed,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyPlaybackRate: item.isPlaying ? 1.0 : 0.0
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

    func clear() {
        artwork = nil
        infoCenter.nowPlayingInfo = nil
    }

    private func register(
        _ remoteCommand: MPRemoteCommand,
        makeCommand: @escaping (MPRemoteCommandEvent) -> Command?
    ) {
        remoteCommand.isEnabled = true
        remoteCommand.addTarget { [weak self] event in
            guard let command = makeCommand(event) else { return .commandFailed }
            Task { @MainActor [weak self] in
                self?.onCommand?(command)
            }
            return .success
        }
    }

    /// The system calls the request handler on its own queue, so it must not belong to the main actor.
    nonisolated private static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
