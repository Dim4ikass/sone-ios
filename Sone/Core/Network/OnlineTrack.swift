import Foundation

enum OnlineSite: String, CaseIterable {
    case youtube, soundcloud, deezer, spotify

    /// Deezer and Spotify only describe songs. The audio comes from one of the other two.
    var hasAudio: Bool { self == .youtube || self == .soundcloud }
}

/// A song as a source describes it, before it has a row in the library.
struct OnlineTrack: Equatable {
    let site: OnlineSite
    let id: String
    let page: String
    var title: String
    var artist: String
    var album: String
    let duration: TimeInterval
    let cover: String?
    /// The source did not name a cover of this song. `CoverFinder` looks for it later.
    var hasGenericCover = false
}

extension OnlineTrack {
    init(youtube id: String, title: String, channel: String, duration: TimeInterval) {
        var title = title
        var artist = channel
        // Channels that YouTube Music creates by itself.
        if artist.hasSuffix(" - Topic") { artist = String(artist.dropLast(8)) }
        if let (left, right) = Self.split(title) { (artist, title) = (left, right) }
        if let open = title.lastIndex(where: { "[(".contains($0) }), open > title.startIndex {
            let suffix = title[open...].trimmingCharacters(in: CharacterSet(charactersIn: "[]() ")).lowercased()
            if Self.suffixes.contains(suffix) {
                title = title[..<open].trimmingCharacters(in: .whitespaces)
            }
        }
        self.init(
            site: .youtube, id: id, page: "https://www.youtube.com/watch?v=\(id)", title: title, artist: artist,
            album: title, duration: duration, cover: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg"
        )
    }

    init(soundcloud id: String, page: String, title: String, artist: String?, user: String, duration: TimeInterval, cover: String?) {
        var title = title
        var name = artist ?? user
        // The uploader is often not the artist, "Artist - Song" says who it is.
        if artist == nil, let (left, right) = Self.split(title) { (name, title) = (left, right) }
        self.init(
            site: .soundcloud, id: id, page: page, title: title, artist: name, album: title, duration: duration,
            cover: cover.flatMap { RemoteCovers.isAllowed($0) ? CoverAddress.best($0) : nil }
        )
    }

    private static let suffixes: Set<String> = [
        "official audio", "official video", "official music video", "audio", "lyrics", "lyric video", "official lyric video"
    ]

    /// "Artist - Song" into its halves.
    private static func split(_ title: String) -> (String, String)? {
        for dash in [" - ", " — ", " – "] {
            guard let place = title.range(of: dash) else { continue }
            let left = title[..<place.lowerBound].trimmingCharacters(in: .whitespaces)
            let right = title[place.upperBound...].trimmingCharacters(in: .whitespaces)
            return left.isEmpty || right.isEmpty ? nil : (left, right)
        }
        return nil
    }
}
