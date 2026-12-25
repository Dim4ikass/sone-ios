import Combine
import Foundation

/// Loads songs for listening without the internet, a few at the same time.
///
/// iOS stops the app soon after it leaves the screen, unless music is playing. A download that ends this way counts
/// as failed and starts again with the next tap. The user can keep all of them away from the mobile network.
@MainActor
final class OfflineDownloadManager: ObservableObject {
    /// Songs that wait or load. How much of them has arrived is in `meter`, for the few views that show it.
    @Published private(set) var active: Set<Track.ID> = []
    let meter = DownloadMeter()
    @Published private(set) var failed: [Track.ID: Track] = [:]

    /// Songs were added to the device or deleted from it.
    var onChange: (() async -> Void)?
    /// Nothing waits or loads anymore. Gets the number of songs that have arrived since the last time.
    var onFinish: ((Int) -> Void)?

    /// The mobile network is not allowed, so the songs wait for Wi-Fi.
    var mayLoad: () -> Bool = { true }
    /// Songs have to wait for Wi-Fi.
    var onWait: (() -> Void)?

    private struct Run {
        let track: Track
        let token: UUID
        let task: Task<Void, Never>
    }

    private static let parallel = 2
    private var waiting: [Track] = []
    private var running: [Track.ID: Run] = [:]
    private var arrived = 0
    private let db = LibraryDatabase.shared

    // MARK: - Commands

    /// Files of the user are on the device already and are left out.
    func download(_ tracks: [Track]) {
        for track in tracks where track.site != nil && !active.contains(track.id) {
            if failed[track.id] != nil { failed[track.id] = nil }
            active.insert(track.id)
            meter.set(0, of: track.id)
            waiting.append(track)
        }
        if !waiting.isEmpty, !mayLoad() { onWait?() }
        startNext()
    }

    /// Call when the network or the setting has changed. What is loading goes back into the row, or the row moves on.
    func networkDidChange() {
        guard !mayLoad() else { return startNext() }
        guard !running.isEmpty else { return }
        let stopped = running.values.map { run in
            run.task.cancel()
            return run.track
        }
        running = [:]
        for track in stopped { meter.set(0, of: track.id) }
        waiting.insert(contentsOf: stopped, at: 0)
        onWait?()
    }

    func cancel(_ ids: Set<Track.ID>) {
        waiting.removeAll { ids.contains($0.id) }
        for id in ids {
            running.removeValue(forKey: id)?.task.cancel()
            end(id)
            if failed[id] != nil { failed[id] = nil }
        }
        // Whoever stops a download does not wait for a message.
        if waiting.isEmpty, running.isEmpty { arrived = 0 }
        startNext()
    }

    /// Deletes the files. The songs stay in the library.
    func delete(_ tracks: [Track]) async {
        cancel(Set(tracks.map(\.id)))
        for track in tracks where track.site != nil {
            await OfflineStorage.shared.remove(track)
            try? await db.removeDownload(of: track.id)
        }
        await onChange?()
    }

    /// Call at launch and after the import of a backup.
    func synchronize() async {
        guard let strangers = try? await db.synchronizeDownloads() else { return }
        for url in strangers { await OfflineStorage.shared.remove(url) }
        await onChange?()
    }

    /// Stops everything and deletes all files.
    func reset() async {
        cancel(active)
        failed = [:]
        await OfflineStorage.shared.clear()
    }

    // MARK: - Work

    private func startNext() {
        while running.count < Self.parallel, !waiting.isEmpty, mayLoad() {
            let track = waiting.removeFirst()
            let token = UUID()
            let task = RequestLimiter.bulk {
                Task { [weak self] in
                    let result = await Result { try await self?.load(track, token: token) }
                    await self?.finish(track, token: token, result)
                }
            }
            running[track.id] = Run(track: track, token: token, task: task)
        }
    }

    private func load(_ track: Track, token: UUID) async throws {
        let url = try await OfflineStorage.shared.save(track) { [weak self] share in
            Task { @MainActor in self?.show(share, of: track.id, token: token) }
        }
        try await db.saveDownload(url, of: track.id)
    }

    private func show(_ share: Double, of id: Track.ID, token: UUID) {
        guard running[id]?.token == token else { return }
        meter.advance(to: share, of: id)
    }

    private func end(_ id: Track.ID) {
        if active.contains(id) { active.remove(id) }
        meter.set(nil, of: id)
    }

    private func finish(_ track: Track, token: UUID, _ result: Result<Void?, Error>) async {
        // The song shows as downloaded before its progress disappears.
        if case .success = result { await onChange?() }
        // Cancelled, and perhaps started again in the meantime.
        guard running[track.id]?.token == token else { return }
        running[track.id] = nil
        end(track.id)
        if case .failure(let error) = result {
            failed[track.id] = track
            DiagnosticLog.shared.add(.warning, .cache, "download, \(track.storedKey ?? ""): \(DiagnosticLog.describe(error))")
            if (error as? URLError)?.code == .notConnectedToInternet { failWaiting() }
        } else {
            arrived += 1
        }
        startNext()
        guard waiting.isEmpty, running.isEmpty, arrived > 0 else { return }
        onFinish?(arrived)
        arrived = 0
    }

    /// Without a connection, the others would fail as well, only later.
    private func failWaiting() {
        for track in waiting {
            end(track.id)
            failed[track.id] = track
        }
        waiting = []
    }
}
