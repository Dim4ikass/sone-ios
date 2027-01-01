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
    actor Pending<Value: Sendable> {
        private struct Request {
            let task: Task<Value?, Never>
            var views = Set<UUID>()
        }
        private var requests: [String: Request] = [:]

        func load(_ key: String, operation: @escaping @Sendable () async -> Value?) async -> Value? {
            guard !Task.isCancelled else { return nil }
            let view = UUID()
            let task: Task<Value?, Never>
            if let existing = requests[key] {
                task = existing.task
            } else {
                task = Task { await operation() }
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

    private static let pending = Pending<UIImage>()
    private static let disk = Pending<UIImage>()

    /// Local thumbnails and collages share disk reads too. Keep this separate from remote requests
    /// so a disappearing prefetch can never make a visible cell wait behind a network delay.
    static func local(
        _ key: String, _ size: CoverImageCache.Size, read: @escaping @Sendable () -> UIImage?
    ) async -> UIImage? {
        guard !Task.isCancelled else { return nil }
        return await disk.load("\(size.rawValue) \(key)") {
            for candidate in size.sharp {
                if let hit = ImageMemory.image(key, candidate) { return hit }
            }
            guard !Task.isCancelled else { return nil }
            return read()
        }
    }
    // A card and a full cover can use exactly the same CDN address. Share its bytes,
    // while keeping the two target sizes and their memory budgets separate.
    private static let transfers = Pending<Data>()

    static func loadAfterDiskMiss(_ address: String, _ size: CoverImageCache.Size) async -> UIImage? {
        guard isAllowed(address) else { return nil }
        return await pending.load("\(size.rawValue) \(address)") {
            for candidate in size.sharp {
                if let hit = ImageMemory.image(address, candidate) { return hit }
            }
            return await download(address, size)
        }
    }

    private static func download(_ address: String, _ size: CoverImageCache.Size) async -> UIImage? {
        let originals = CoverAddress.candidates(address, for: size)
        // Try the same size on a second CDN before exhausting every size on an unreachable host.
        var candidates = originals
        if let first = originals.first, let alternate = CoverAddress.alternate(first) {
            candidates.insert(alternate, at: 1)
        }
        for candidate in candidates {
            guard !Task.isCancelled else { return nil }
            guard let url = URL(string: candidate) else { continue }
            let response = await transfers.load(candidate) {
                var request = URLRequest(url: url)
                request.timeoutInterval = 8
                return try? await HTTP.data(request)
            }
            guard let data = response, data.count < sizeLimit, !Task.isCancelled else { continue }
            let image = CoverImageCache.save(data, for: address, size, isLetterboxed: CoverAddress.isLetterboxed(candidate))
            if let image { return image }
        }
        // A smaller local copy remains useful even when fetching sharper artwork fails.
        return await CoverImageCache.preview(address, for: size, sharpFailed: true)
    }
}
