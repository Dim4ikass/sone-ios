import UIKit

/// Brings covers from the image servers of the known sources into `CoverImageCache`.
enum RemoteCovers {
    private static let hosts = [".ytimg.com", ".sndcdn.com", ".scdn.co", ".spotifycdn.com", ".dzcdn.net"]
    private static let sizeLimit = 10 * 1024 * 1024

    /// Only the image servers of the known sources. A backup may contain any address.
    static func isAllowed(_ address: String) -> Bool {
        guard let url = URL(string: address), url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return hosts.contains(where: host.hasSuffix)
    }

    /// Without the network.
    static func stored(_ address: String, _ size: CoverImageCache.Size = .full) -> UIImage? {
        isAllowed(address) ? CoverImageCache.image(address, size) : nil
    }

    static func load(_ address: String, _ size: CoverImageCache.Size = .full) async -> UIImage? {
        guard isAllowed(address) else { return nil }
        if let image = CoverImageCache.image(address, size) { return image }
        for candidate in CoverAddress.candidates(address, for: size) {
            guard !Task.isCancelled, let url = URL(string: candidate) else { return nil }
            guard let data = try? await HTTP.data(URLRequest(url: url)), data.count < sizeLimit else { continue }
            let image = await Task.detached(priority: .utility) {
                CoverImageCache.save(data, for: address, size, isLetterboxed: CoverAddress.isLetterboxed(candidate))
            }.value
            if let image { return image }
        }
        return nil
    }
}
