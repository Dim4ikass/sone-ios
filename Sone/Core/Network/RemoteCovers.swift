import UIKit

/// Brings covers from the image servers of the known sources into `CoverImageCache`.
enum RemoteCovers {
    private static let hosts = [".ytimg.com", ".sndcdn.com", ".scdn.co", ".spotifycdn.com", ".dzcdn.net"]
    private static let sizeLimit = 10 * 1024 * 1024

    /// Only the image servers of the known sources. A backup may contain any address.
    static func isAllowed(_ address: String) -> Bool {
        guard let url = URL(string: address), url.scheme == "https", let host = url.host?.lowercased(),
              !url.path.isEmpty, url.path != "/", !url.path.contains("/cover//"), !url.path.contains("/artist//")
        else { return false }
        return hosts.contains(where: host.hasSuffix)
    }

    /// Without the network.
    static func stored(_ address: String, _ size: CoverImageCache.Size = .full) -> UIImage? {
        isAllowed(address) ? CoverImageCache.image(address, size) : nil
    }

    /// A collage, mini player and list frequently need the same artwork at once.
    private actor Pending {
        private struct Request {
            let task: Task<UIImage?, Never>
            var views = Set<UUID>()
        }
        private var requests: [String: Request] = [:]

        func load(_ address: String, _ size: CoverImageCache.Size) async -> UIImage? {
            guard !Task.isCancelled else { return nil }
            let key = "\(size.rawValue) \(address)"
            if let hit = ImageMemory.image(address, size) { return hit }
            let view = UUID()
            let task: Task<UIImage?, Never>
            if let existing = requests[key] {
                task = existing.task
            } else {
                task = Task { await RemoteCovers.download(address, size) }
                requests[key] = Request(task: task)
            }
            requests[key]?.views.insert(view)
            defer { release(key, view) }
            return await withTaskCancellationHandler {
                await task.value
            } onCancel: {
                Task { await self.release(key, view) }
            }
        }

        private func release(_ key: String, _ view: UUID) {
            guard requests[key]?.views.remove(view) != nil, requests[key]?.views.isEmpty == true else { return }
            requests.removeValue(forKey: key)?.task.cancel()
        }
    }

    private static let pending = Pending()

    static func loadAfterDiskMiss(_ address: String, _ size: CoverImageCache.Size) async -> UIImage? {
        guard isAllowed(address) else { return nil }
        return await pending.load(address, size)
    }

    private static func download(_ address: String, _ size: CoverImageCache.Size) async -> UIImage? {
        for candidate in CoverAddress.candidates(address, for: size) {
            guard !Task.isCancelled else { return nil }
            guard let url = URL(string: candidate) else { continue }
            var request = URLRequest(url: url)
            request.timeoutInterval = 5
            guard let data = try? await HTTP.data(request), data.count < sizeLimit, !Task.isCancelled else { continue }
            let image = await Task.detached(priority: .userInitiated) {
                CoverImageCache.save(data, for: address, size, isLetterboxed: CoverAddress.isLetterboxed(candidate))
            }.value
            if let image { return image }
        }
        return nil
    }
}
