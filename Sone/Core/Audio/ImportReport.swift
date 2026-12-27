import Foundation

/// Where the songs of a pasted list go.
enum ImportTarget: Equatable {
    /// The name of a new playlist. Another list with this name adds to it.
    case playlist(String)
    case favorites
}

/// What the archive of a whole account has brought.
struct ProfileImportResult: Equatable {
    let name: String
    var playlists = 0
    /// In these playlists.
    var songs = 0
    /// New in the favorites.
    var favorites = 0
    /// Files without a single song.
    var skipped: Int
    var stop: ImportStop? = nil

    init(name: String, skipped: Int) {
        self.name = name
        self.skipped = skipped
    }
}

enum ImportReport: Equatable {
    case playlist(PlaylistImportResult)
    case favorites(added: Int, total: Int, stop: ImportStop?)
    case profile(ProfileImportResult)

    /// Why it has ended early.
    var stop: ImportStop? {
        switch self {
        case .playlist(let result): return result.stop
        case .favorites(_, _, let stop): return stop
        case .profile(let result): return result.stop
        }
    }

    /// The only playlist it went to.
    var playlistID: String? {
        if case .playlist(let result) = self { return result.playlistID }
        return nil
    }
}

extension PlaylistImportResult {
    /// The next portion of the same playlist.
    func adding(to earlier: PlaylistImportResult?) -> PlaylistImportResult {
        var sum = self
        sum.added += earlier?.added ?? 0
        return sum
    }
}
