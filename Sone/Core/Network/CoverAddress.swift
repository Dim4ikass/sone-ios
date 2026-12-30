import Foundation

/// The image servers keep every cover in several sizes and name the size in the address.
enum CoverAddress {
    /// Alternate public Deezer image host for a failed CDN route. Never forward signed URLs or credentials.
    static func alternate(_ address: String) -> String? {
        guard var parts = URLComponents(string: address), parts.scheme == "https",
              parts.user == nil, parts.password == nil, parts.port == nil,
              parts.query == nil, parts.fragment == nil, parts.path.hasPrefix("/images/"),
              RemoteCovers.isAllowed(address) else { return nil }
        switch parts.host {
        case "cdn-images.dzcdn.net": parts.host = "e-cdns-images.dzcdn.net"
        case "e-cdns-images.dzcdn.net": parts.host = "cdn-images.dzcdn.net"
        default: return nil
        }
        return parts.string
    }

    /// Stored in the library: the largest form that exists for every cover of the site.
    static func best(_ address: String) -> String {
        guard let site = site(of: address) else { return address }
        switch site {
        case .deezer: return resized(address, deezer: "1000x1000")
        case .spotify: return resized(address, spotify: "0000b273")
        case .soundcloud: return resized(address, soundcloud: "t500x500")
        case .youtube: return resized(address, youtube: "hqdefault")
        }
    }

    /// What to ask for, one after another. A cover from an old backup may name a small size, it is enlarged here.
    static func candidates(_ address: String, for size: CoverImageCache.Size) -> [String] {
        guard let site = site(of: address) else { return [address] }
        let wanted: [String]
        switch (site, size) {
        case (.deezer, .row): wanted = [resized(address, deezer: "250x250"), resized(address, deezer: "500x500")]
        case (.spotify, .row): wanted = [resized(address, spotify: "00001e02")]
        case (.soundcloud, .row): wanted = [resized(address, soundcloud: "t300x300")]
        case (.youtube, .row): wanted = [resized(address, youtube: "mqdefault")]
        case (.deezer, .card): wanted = [resized(address, deezer: "500x500"), resized(address, deezer: "250x250")]
        case (.deezer, .full): wanted = [best(address), resized(address, deezer: "500x500")]
        // Only videos in HD have the first one.
        case (.youtube, .full): wanted = [resized(address, youtube: "maxresdefault"), best(address)]
        case (_, .card), (_, .full): wanted = [best(address)]
        }
        var seen = Set<String>()
        return (wanted + [address]).filter { seen.insert($0).inserted }
    }

    /// YouTube puts a wide picture into a 4:3 frame with black bars above and below.
    static func isLetterboxed(_ address: String) -> Bool {
        ["/hqdefault.jpg", "/sddefault.jpg"].contains(where: address.hasSuffix)
    }

    // MARK: - Sites

    private enum Site { case deezer, spotify, soundcloud, youtube }

    private static func site(of address: String) -> Site? {
        guard let host = URL(string: address)?.host?.lowercased() else { return nil }
        if host.hasSuffix(".dzcdn.net") { return .deezer }
        if host.hasSuffix(".scdn.co") || host.hasSuffix(".spotifycdn.com") { return .spotify }
        if host.hasSuffix(".sndcdn.com") { return .soundcloud }
        return host.hasSuffix(".ytimg.com") ? .youtube : nil
    }

    /// ".../cover/<hash>/250x250-000000-80-0-0.jpg"
    private static func resized(_ address: String, deezer size: String) -> String {
        replacing("/[0-9]+x[0-9]+-", in: address, with: "/\(size)-")
    }

    /// Covers of albums only: ".../image/ab67616d<size><hash>". Pictures of playlists have other numbers.
    private static func resized(_ address: String, spotify size: String) -> String {
        replacing("/image/ab67616d(0000b273|00001e02|00004851)", in: address, with: "/image/ab67616d\(size)")
    }

    /// ".../artworks-<name>-large.jpg"
    private static func resized(_ address: String, soundcloud size: String) -> String {
        replacing("-(large|t[0-9]+x[0-9]+)\\.", in: address, with: "-\(size).")
    }

    /// ".../vi/<id>/hqdefault.jpg"
    private static func resized(_ address: String, youtube name: String) -> String {
        replacing("/(maxres|hq|mq|sd|)default\\.jpg$", in: address, with: "/\(name).jpg")
    }

    private static func replacing(_ pattern: String, in address: String, with text: String) -> String {
        address.replacingOccurrences(of: pattern, with: text, options: .regularExpression)
    }
}
