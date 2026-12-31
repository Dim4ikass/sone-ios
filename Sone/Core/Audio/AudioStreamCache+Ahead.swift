import Foundation

/// Loads tracks that nobody waits for.
extension AudioStreamCache {
    /// Nobody waits for the first piece here, and every request costs radio time.
    private static let aheadSize: Int64 = 512 * 1024

    /// Returns when the whole track is on disk. Every track that is played now goes first.
    func cacheAhead(_ track: Track) async throws {
        try prepare()
        guard let name = track.storageName else { throw OnlineFailure.unavailable }
        guard stored(name) == nil else { return }
        try await waitForStreams(name)
        guard stored(name) == nil else { return }
        guard OfflineStorage.file(for: track) == nil else { return }
        var audio = try await SongResolver.audio(for: track, quality: NetworkStatus.shared.streamQuality)
        let part = folder.appendingPathComponent(UUID().uuidString + Self.partSuffix)
        defer { try? FileManager.default.removeItem(at: part) }
        try Data().write(to: part)
        let handle = try FileHandle(forWritingTo: part)
        defer { try? handle.close() }
        var start: Int64 = 0
        while start < audio.size {
            try await waitForStreams(name)
            guard OfflineStorage.file(for: track) == nil else { return }
            let end = min(start + Self.aheadSize, audio.size)
            try handle.write(contentsOf: try await audio.load(start..<end))
            start = end
        }
        try Task.checkCancellation()
        // Somebody may have played it in the meantime.
        guard stored(name, atLeast: audio.quality) == nil else { return }
        _ = try store(part, as: name, audio.quality, audio.fileExtension)
    }

    func usedBytes() -> Int64 {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return urls.reduce(0) { $0 + OfflineStorage.size(of: $1) }
    }

    /// Also makes sure that no piece is loaded over the mobile network, even before anybody has cancelled the download.
    private func waitForStreams(_ name: String) async throws {
        while true {
            let busy = await OfflineStorage.shared.isBusy
            try Task.checkCancellation()
            guard NetworkStatus.shared.isUnmeteredWiFi, !ProcessInfo.processInfo.isLowPowerModeEnabled,
                  downloads[name] == nil else { throw CancellationError() }
            if !busy && downloads.isEmpty { return }
            try await Task.sleep(for: .seconds(1))
        }
    }
}
