import Foundation

/// A link to a playlist, an album or a single song, reduced to what names it. Two forms of the same
/// link are equal, so importing it again updates the playlist instead of making a second one.
enum PlaylistLink: Equatable {
    enum Kind: String {
        case track, playlist, album
    }

    case youtubePlaylist(String)
    case youtubeVideo(String)
    /// The address of a set or a track without its query.
    case soundcloud(String)
    case spotify(Kind, String)
    case deezer(Kind, String)
    /// Owner and number of the list, "-147845620_2083". Some lists open only with the hash from their link.
    case vk(String, hash: String?)

    private static let lengthLimit = 4096
    private static let shorteners: Set<String> = [
        "on.soundcloud.com", "spotify.link", "spotify.app.link", "link.deezer.com", "deezer.page.link", "dzr.page.link"
    ]

    /// - Parameter text: What the user pasted. Apps like to share a sentence with a link in it.
    init?(_ text: String) {
        guard let address = Self.address(in: text), let host = address.host?.lowercased() else { return nil }
        let path = address.path.split(separator: "/").map(String.init)
        switch host {
        case "youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com", "youtu.be":
            self.init(youtube: address, host: host, path: path)
        case "soundcloud.com", "www.soundcloud.com", "m.soundcloud.com":
            guard path.count >= 2 else { return nil }
            // A private set carries its key in the path, everything behind "?" is only tracking.
            self = .soundcloud("https://soundcloud.com/" + path.joined(separator: "/"))
        case "open.spotify.com", "play.spotify.com":
            var path = path
            if let first = path.first, first == "embed" || first.hasPrefix("intl-") { path.removeFirst() }
            guard path.count >= 2, let kind = Kind(rawValue: path[0]), Self.isSpotifyID(path[1]) else { return nil }
            self = .spotify(kind, path[1])
        case "deezer.com", "www.deezer.com":
            var path = path
            // "/de/playlist/1" in front of the kind is the language.
            if path.count >= 3, path[0].count == 2 { path.removeFirst() }
            guard path.count >= 2, let kind = Kind(rawValue: path[0]), path[1].utf8.count <= 19,
                  !path[1].isEmpty, path[1].utf8.allSatisfy((48...57).contains) else { return nil }
            self = .deezer(kind, path[1])
        case "vk.com", "www.vk.com", "m.vk.com", "vk.ru", "www.vk.ru", "m.vk.ru":
            self.init(vk: address, path: path)
        default:
            return nil
        }
    }

    private init?(youtube address: URLComponents, host: String, path: [String]) {
        func value(_ name: String) -> String? {
            address.queryItems?.first { $0.name == name }?.value.flatMap { $0.isEmpty ? nil : $0 }
        }
        if let list = value("list") {
            guard list.utf8.count <= 128, list.unicodeScalars.allSatisfy({
                $0.isASCII && ($0.properties.isAlphabetic || $0.properties.numericType != nil || $0 == "_" || $0 == "-")
            }) else { return nil }
            self = .youtubePlaylist(list)
            return
        }
        let id: String?
        if host == "youtu.be" {
            id = path.first
        } else if let first = path.first, ["shorts", "embed", "live"].contains(first) {
            id = path.dropFirst().first
        } else {
            id = value("v")
        }
        guard let id, YouTube.isID(id) else { return nil }
        self = .youtubeVideo(id)
    }

    /// "/music/playlist/1_2_hash", "/music/album/…", "/audio_playlist1_2", "?act=audio_playlist1_2&access_hash=…" and
    /// "?z=audio_playlist1_2/hash".
    private init?(vk address: URLComponents, path: [String]) {
        func value(_ name: String) -> String? { address.queryItems?.first { $0.name == name }?.value }
        let mark = "audio_playlist"
        var name: String?
        if path.count >= 3, path[0] == "music", ["playlist", "album"].contains(path[1]) {
            name = path[2]
        } else if let part = [value("act"), value("z"), path.first].compactMap({ $0 }).first(where: { $0.hasPrefix(mark) }) {
            name = String(part.dropFirst(mark.count))
        }
        guard let parts = name?.split(whereSeparator: { "_/%".contains($0) }).map(String.init), parts.count >= 2,
              Int64(parts[0]) != nil, let number = Int64(parts[1]), number >= 0 else { return nil }
        let hash = (parts.count > 2 ? parts[2] : value("access_hash") ?? "").filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        self = .vk("\(parts[0])_\(parts[1])", hash: hash.isEmpty ? nil : hash)
    }

    /// Named like this in the column `source_url`, the same as on Windows.
    var canonical: String {
        switch self {
        case .youtubePlaylist(let id): return "https://www.youtube.com/playlist?list=\(id)"
        case .youtubeVideo(let id): return "https://www.youtube.com/watch?v=\(id)"
        case .soundcloud(let address): return address
        case .spotify(let kind, let id): return "https://open.spotify.com/\(kind.rawValue)/\(id)"
        case .deezer(let kind, let id): return "https://www.deezer.com/\(kind.rawValue)/\(id)"
        case .vk(let list, _): return "https://vk.com/music/playlist/\(list)"
        }
    }

    /// Nil for VK, which names songs but plays none.
    var site: OnlineSite? {
        switch self {
        case .youtubePlaylist, .youtubeVideo: return .youtube
        case .soundcloud: return .soundcloud
        case .spotify: return .spotify
        case .deezer: return .deezer
        case .vk: return nil
        }
    }

    /// One song instead of a list.
    var isSong: Bool {
        switch self {
        case .youtubeVideo, .spotify(.track, _), .deezer(.track, _): return true
        case .youtubePlaylist, .spotify, .deezer, .vk: return false
        case .soundcloud(let address): return !address.contains("/sets/")
        }
    }

    /// True when `resolve` can do something with the text. Does not ask the network.
    static func isLink(_ text: String) -> Bool {
        if PlaylistLink(text) != nil { return true }
        return address(in: text)?.host.map { shorteners.contains($0.lowercased()) } ?? false
    }

    /// Short links of the apps lead to the real address.
    static func resolve(_ text: String) async throws -> PlaylistLink? {
        if let link = PlaylistLink(text) { return link }
        guard let address = address(in: text), let host = address.host?.lowercased(), shorteners.contains(host),
              let url = address.url else { return nil }
        var request = URLRequest(url: url)
        request.setValue(HTTP.browser, forHTTPHeaderField: "User-Agent")
        return try await HTTP.destination(of: request).flatMap { PlaylistLink($0.absoluteString) }
    }

    static func isSpotifyID(_ id: String) -> Bool {
        id.utf8.count == 22 && id.utf8.allSatisfy { byte in
            (48...57).contains(byte) || (65...90).contains(byte) || (97...122).contains(byte)
        }
    }

    /// The first web address in the text. Without a port or a name, always https.
    /// A profile is a prompt for the export menu. It never grants access to a user's library.
    static func isSpotifyProfile(_ text: String) -> Bool {
        guard let url = address(in: text), let host = url.host?.lowercased(),
              ["open.spotify.com", "play.spotify.com"].contains(host) else { return false }
        var path = url.path.split(separator: "/")
        if path.first?.hasPrefix("intl-") == true { path.removeFirst() }
        return path.count == 2 && path[0] == "user"
    }

    private static func address(in text: String) -> URLComponents? {
        guard text.utf8.count <= lengthLimit else { return nil }
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        let hasScheme = { (word: String) in word.lowercased().hasPrefix("https://") || word.lowercased().hasPrefix("http://") }
        guard var word = words.first(where: hasScheme) ?? (words.count == 1 ? words.first : nil) else { return nil }
        if word.hasPrefix("spotify:") {
            // "spotify:playlist:ID", as the desktop app copies it.
            word = "https://open.spotify.com/" + word.dropFirst(8).replacingOccurrences(of: ":", with: "/")
        }
        if !hasScheme(word) { word = "https://" + word }
        guard var address = URLComponents(string: word), address.port == nil, address.user == nil,
              address.password == nil, address.path.count > 1 || address.query != nil else { return nil }
        address.scheme = "https"
        address.fragment = nil
        return address
    }
}
