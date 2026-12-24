import UIKit

enum PlaybackState: Equatable {
    case idle
    case preparing
    case playing
    case paused
    /// Another app or a call took the audio session. Playback resumes by itself if iOS allows it.
    case interrupted
    case failed(PlaybackError)
}

enum PlaybackError: Error, Equatable {
    case session
    case engine
    case unreadableSource
}

/// Format of the audio that is loaded into the engine.
struct SourceInfo: Equatable {
    /// File type such as "MP3", or nil for synthesized sound.
    let fileKind: String?
    let sampleRate: Double
    let channelCount: Int
}

/// Where the sound goes and at which hardware rate.
struct OutputInfo: Equatable {
    var name: String?
    var sampleRate: Double = 0
}

/// Localized texts and artwork for the lock screen, supplied by the app layer.
struct TrackPresentation {
    let title: String
    let artist: String
    let artwork: UIImage
}
