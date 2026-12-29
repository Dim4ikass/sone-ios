import UIKit

enum PlaybackState: Equatable {
    case idle
    case preparing
    case playing
    case paused
    /// Another app or a call took the audio session. Playback resumes by itself if iOS allows it.
    case interrupted
    case failed(PlaybackError)

    func seekTarget(_ time: TimeInterval, duration: TimeInterval, hasSource: Bool) -> TimeInterval? {
        guard time.isFinite, hasSource || self == .paused || self == .preparing else { return nil }
        return min(max(0, time), max(0, duration))
    }
}

enum PlaybackError: Error, Equatable {
    case session
    case engine
    case unreadableSource
    /// The track is on the internet, and there is no connection.
    case offline
    /// No site has the track, or not in a form that can be played.
    case notFound

    init(_ error: Error) {
        switch error {
        case let error as PlaybackError: self = error
        case is URLError: self = .offline
        case is OnlineFailure: self = .notFound
        default: self = .unreadableSource
        }
    }
}

/// Where the sound really comes from. A song from Deezer or Spotify plays from YouTube or SoundCloud.
enum AudioPlatform: Equatable {
    case youtube, soundcloud
    /// A file on this device.
    case local
}

/// The audio that is loaded into the engine. While a track is loading, only the known fields are filled.
struct SourceInfo: Equatable {
    /// Nil without a track, and until a song from Deezer or Spotify is found somewhere.
    var platform: AudioPlatform?
    /// File type such as "MP3". Nil as long as it is not known.
    var fileKind: String?
    /// 0 until the file is open.
    var sampleRate: Double = 0
    var channelCount = 0

    /// What is known about a track before its audio is there.
    init(expecting track: Track? = nil) {
        guard let track else { return }
        switch track.source {
        case .file(let url):
            (platform, fileKind) = (.local, url.pathExtension.uppercased())
        case .online(let song):
            platform = AudioPlatform(song.site)
        }
    }

    init(platform: AudioPlatform?, fileKind: String?, sampleRate: Double, channelCount: Int) {
        self.platform = platform
        self.fileKind = fileKind
        self.sampleRate = sampleRate
        self.channelCount = channelCount
    }
}

extension AudioPlatform {
    /// Nil for sites that only describe songs.
    init?(_ site: OnlineSite) {
        switch site {
        case .youtube: self = .youtube
        case .soundcloud: self = .soundcloud
        case .deezer, .spotify: return nil
        }
    }
}

/// Where the sound goes and at which hardware rate.
struct OutputInfo: Equatable {
    enum Kind { case speaker, headphones, wireless }

    var kind = Kind.speaker
    var name: String?
    var sampleRate: Double = 0
}

/// Localized texts and artwork for the lock screen, supplied by the app layer.
struct TrackPresentation {
    let title: String
    let artist: String
    let artwork: UIImage
}

/// Active radio stream generated from a seed track or artist.
enum RadioSource: Equatable {
    case track(id: Track.ID, title: String, artist: String?)
    case artist(name: String, deezerID: Int64?)
}
