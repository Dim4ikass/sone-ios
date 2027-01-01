import Foundation

/// Loads tracks that nobody waits for.
extension AudioStreamCache {
    /// Nobody waits for the first piece here, and every request costs radio time.
    private static let aheadSize: Int64 = 512 * 1024

    func resolveUpcoming(_ track: Track, name: String, quality: StreamQuality) async throws -> RemoteAudio {
        if let item = upcoming, item.name == name, item.quality == quality,
           item.until > ProcessInfo.processInfo.systemUptime {
            upcoming = nil
            return item.audio
        }
        return try await SongResolver.audio(for: track, quality: quality)
    }

    /// The second skip only needs a short-lived address, never another speculative audio file.
    func prepareAddress(_ track: Track) async throws {
        guard let name = track.storageName, downloads.isEmpty, stored(name) == nil,
              OfflineStorage.file(for: track) == nil, NetworkStatus.shared.isUnmeteredWiFi,
              !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
        try Task.checkCancellation()
        let quality = NetworkStatus.shared.streamQuality
        let audio = try await SongResolver.audio(for: track, quality: quality)
        try Task.checkCancellation()
        if downloads[name] == nil { upcoming = (name, quality, audio, ProcessInfo.processInfo.systemUptime + 180) }
    }

    /// Wi-Fi loads the file. An opted-in cellular connection prepares only one prefix for the queue.
    func cacheAhead(_ track: Track, nextInQueue: Bool = false) async throws {
        try prepare()
        guard let name = track.storageName else { throw OnlineFailure.unavailable }
        guard stored(name) == nil else { return }
        if nextInQueue, NetworkStatus.shared.canWarmCellular {
            guard !ProcessInfo.processInfo.isLowPowerModeEnabled, downloads.isEmpty,
                  OfflineStorage.file(for: track) == nil, !(await OfflineStorage.shared.isBusy) else { return }
            try Task.checkCancellation()
            let quality = NetworkStatus.shared.streamQuality
            if prefix?.name == name, prefix?.requested == quality { return }
            var audio = try await resolveUpcoming(track, name: name, quality: quality)
            try Task.checkCancellation()
            guard NetworkStatus.shared.canWarmCellular, NetworkStatus.shared.streamQuality == quality, downloads.isEmpty,
                  !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
            let end = min(audio.size, 256 * 1024)
            guard end > 0 else { return }
            let data = try await audio.load(0..<end)
            try Task.checkCancellation()
            if data.count == Int(end), downloads[name] == nil { prefix = (name, quality, audio, data) }
            return
        }
        try await waitForStreams(name)
        guard stored(name) == nil else { return }
        guard OfflineStorage.file(for: track) == nil else { return }
        let quality = NetworkStatus.shared.streamQuality
        var audio = try await resolveUpcoming(track, name: name, quality: quality)
        try Task.checkCancellation()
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
            let data = try await audio.load(start..<end)
            try Task.checkCancellation()
            if nextInQueue, start == 0, end < audio.size, data.count == Int(end), downloads[name] == nil {
                prefix = (name, quality, audio, data)
            }
            try handle.write(contentsOf: data)
            start = end
        }
        try Task.checkCancellation()
        // Somebody may have played it in the meantime.
        guard stored(name, atLeast: audio.quality) == nil else { return }
        _ = try store(part, as: name, audio.quality, audio.fileExtension)
        if prefix?.name == name { prefix = nil }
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
