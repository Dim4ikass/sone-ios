import Foundation

/// Shared IDs only. Neither paths nor media addresses are accepted from the relay.
enum ConnectTrack {
    static func valid(_ key: String) -> Bool {
        let parts = key.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, OnlineSite(rawValue: String(parts[0])) != nil,
              (1...128).contains(parts[1].utf8.count) else { return false }
        return parts[1].utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) ||
                $0 == 45 || $0 == 46 || $0 == 95
        }
    }

    static func key(_ track: Track?) -> String? {
        guard let track, case .online(let reference) = track.source else { return nil }
        let key = reference.site.rawValue + ":" + reference.id
        return valid(key) ? key : nil
    }
}

extension LibraryDatabase {
    /// Preserve duplicate occurrences, including the selected occurrence. Missing neighbours are skipped.
    func connectQueue(_ snapshot: SyncClient.RemoteQueue) throws -> PlaybackQueue? {
        guard snapshot.valid else { return nil }
        let ids = snapshot.items.map { ConnectTrack.valid($0.id) ? $0.id : "" }
        guard !ids[snapshot.index].isEmpty else { return nil }
        let json = String(decoding: try JSONEncoder().encode(ids), as: UTF8.self)
        let rows = try open().rows("""
            SELECT j.key AS place, \(Self.trackColumns) FROM json_each(?) j
            JOIN tracks t ON t.source=substr(j.value,1,instr(j.value,':')-1)
              AND t.external_id=substr(j.value,instr(j.value,':')+1)
            WHERE j.value!='' ORDER BY j.key
            """, [json])
        var tracks: [Track] = []
        var current: Int?
        for row in rows {
            guard let track = Self.track(row) else { continue }
            if row["place"] == String(snapshot.index) { current = tracks.count }
            tracks.append(track)
        }
        guard let current else { return nil }
        return PlaybackQueue(list: tracks, positions: Array(tracks.indices), current: current,
                             shuffle: .off, repeatMode: .off)
    }
}

@MainActor
enum ConnectTransfer {
    enum Failure: Error { case unavailable, interrupted }
    private static var inProgress = false

    static func automatic(sync: SyncService, audio: AudioEngineManager,
                          allowed: @escaping @MainActor () -> Bool) async -> Bool {
        guard allowed(), !Task.isCancelled, !inProgress, !audio.isActive,
              let account = sync.account, !account.isRevoked,
              let token = SyncKeychain.token,
              let server = SyncServer(address: account.url.absoluteString, token: token) else { return false }
        let client = SyncClient(server: server, device: SyncAccount.device(in: .standard))
        do {
            try await take(client: client, target: nil, audio: audio) {
                allowed() && sync.account?.profileID == account.profileID &&
                    sync.account?.url == account.url && sync.account?.isRevoked == false
            }
            return true
        } catch { return false }
    }

    /// A nil target is automatic and requires one unambiguous active receiver.
    static func take(client: SyncClient, target: String?, audio: AudioEngineManager,
                     allowed: @MainActor () -> Bool) async throws {
        guard !inProgress else { throw Failure.interrupted }
        inProgress = true
        defer { inProgress = false }
        let candidates = try await client.receivers(fresh: true).filter { device in
            device.playing && (target == nil || device.id == target)
        }
        guard candidates.count == 1, let device = candidates.first, device.supports_handoff == true,
              let snapshot = device.queue,
              let queue = try await LibraryDatabase.shared.connectQueue(snapshot),
              let track = queue.current else { throw Failure.unavailable }
        guard allowed(), !Task.isCancelled, !audio.isActive, audio.state != .interrupted else {
            throw Failure.interrupted
        }
        let previousSource = audio.radioSource
        let previous = audio.queue
        let position = audio.currentTime
        audio.stop()
        audio.restore(queue, at: Double(snapshot.position_ms) / 1000)
        audio.resume()
        let ownsTrack = { audio.currentTrack?.id == track.id && audio.queue.revision == queue.revision }
        do {
            try await waitForPlayback(audio) { allowed() && ownsTrack() }
            let refreshed = try await client.receivers(fresh: true).filter { $0.playing && (target == nil || $0.id == target) }
            guard refreshed.count == 1, let active = refreshed.first, active.id == device.id,
                  active.queue?.revision == snapshot.revision, active.queue?.index == snapshot.index,
                  audio.isPlaying, allowed(), ownsTrack(), !Task.isCancelled else { throw Failure.interrupted }
            if let time = active.queue?.position_ms, audio.duration > 0, abs(audio.currentTime - Double(time) / 1000) > 1.5 {
                audio.seek(to: Double(time) / 1000)
                try await waitForPlayback(audio) { allowed() && ownsTrack() }
            }
            let order = SyncClient.Order(target: device.id, action: .take,
                                         revision: snapshot.revision, index: snapshot.index)
            guard allowed(), !Task.isCancelled, ownsTrack(), audio.isPlaying else { throw Failure.interrupted }
            try await client.control(order)
            try await confirm(client, order) { allowed() && ownsTrack() && audio.isPlaying }
        } catch {
            // Never interrupt a later manual track selection. Roll back only our own attempted transfer.
            if ownsTrack() {
                audio.stop()
                if previous.current != nil {
                    audio.restore(previous, at: position)
                    audio.radioSource = previousSource
                }
            }
            throw error
        }
    }

    /// Streaming seeks may also enter the preparing state before audio is playing again.
    private static func waitForPlayback(_ audio: AudioEngineManager, allowed: @MainActor () -> Bool) async throws {
        for _ in 0..<80 {
            guard allowed(), audio.isActive, !Task.isCancelled else { throw Failure.interrupted }
            if audio.isPlaying { return }
            try await Task.sleep(for: .milliseconds(125))
        }
        throw Failure.interrupted
    }

    static func send(client: SyncClient, target: String, audio: AudioEngineManager,
                     allowed: @MainActor () -> Bool) async throws {
        guard !inProgress, allowed(), !Task.isCancelled, audio.isPlaying,
              let key = ConnectTrack.key(audio.currentTrack), (0...86400).contains(audio.currentTime) else {
            throw Failure.unavailable
        }
        inProgress = true
        defer { inProgress = false }
        let id = audio.currentTrack?.id
        let revision = audio.queue.revision
        let order = SyncClient.Order(target: target, action: .handoff, trackID: key,
                                     position: Int(audio.currentTime * 1000))
        try await client.control(order)
        try await confirm(client, order) {
            allowed() && audio.currentTrack?.id == id && audio.queue.revision == revision && audio.isPlaying
        }
        audio.pause()
    }

    /// A POST acknowledges delivery to the mailbox only. A matching receiver acknowledgement means playback changed.
    /// A short outage only repeats the read, the command itself is never sent twice.
    static func confirm(_ client: SyncClient, _ order: SyncClient.Order,
                        allowed: @MainActor () -> Bool) async throws {
        var failures = 0
        for _ in 0..<8 {
            try await Task.sleep(for: .seconds(1))
            guard allowed() else { throw Failure.interrupted }
            let devices: [SyncClient.Receiver]
            do {
                devices = try await client.receivers()
                failures = 0
            } catch {
                failures += 1
                guard allowed(), !Task.isCancelled else { throw Failure.interrupted }
                guard failures < 3, SyncClient.canRetryRoster(error) else { throw error }
                continue
            }
            guard allowed(), !Task.isCancelled else { throw Failure.interrupted }
            if let device = devices.first(where: { $0.id == order.target }),
               device.accepted_handoff == order.id.uuidString.lowercased(),
               device.playing == (order.action == .handoff) { return }
        }
        throw Failure.interrupted
    }
}
