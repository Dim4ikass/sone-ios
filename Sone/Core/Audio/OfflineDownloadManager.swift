import Combine
import Foundation

/// Loads songs for listening without the internet, a few at the same time.
///
/// iOS stops the app soon after it leaves the screen, unless music is playing. A download that ends this way counts
/// as failed and starts again with the next tap.
@MainActor
final class OfflineDownloadManager: ObservableObject {
    /// The share that has arrived of every song that waits or loads.
    @Published private(set) var progress: [Track.ID: Double] = [:]
    @Published private(set) var failed: [Track.ID: Track] = [:]

    /// Songs were added to the device or deleted from it.
    var onChange: (() async -> Void)?
    /// Nothing waits or loads anymore. Gets the number of songs that have arrived since the last time.
    var onFinish: ((Int) -> Void)?

    private struct Run {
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
        for track in tracks where track.site != nil && progress[track.id] == nil {
            failed[track.id] = nil
            progress[track.id] = 0
            waiting.append(track)
        }
        startNext()
    }

    func cancel(_ ids: Set<Track.ID>) {
        waiting.removeAll { ids.contains($0.id) }
        for id in ids {
            running.removeValue(forKey: id)?.task.cancel()
            progress[id] = nil
            failed[id] = nil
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
        cancel(Set(progress.keys))
        failed = [:]
        await OfflineStorage.shared.clear()
    }

    // MARK: - Work

    private func startNext() {
        while running.count < Self.parallel, !waiting.isEmpty {
            let track = waiting.removeFirst()
            let token = UUID()
            let task = Task { [weak self] in
                let result = await Result { try await self?.load(track, token: token) }
                await self?.finish(track, token: token, result)
            }
            running[track.id] = Run(token: token, task: task)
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
        progress[id] = max(progress[id] ?? 0, share)
    }

    private func finish(_ track: Track, token: UUID, _ result: Result<Void?, Error>) async {
        // The song shows as downloaded before its progress disappears.
        if case .success = result { await onChange?() }
        // Cancelled, and perhaps started again in the meantime.
        guard running[track.id]?.token == token else { return }
        running[track.id] = nil
        progress[track.id] = nil
        if case .failure(let error) = result {
            failed[track.id] = track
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
            progress[track.id] = nil
            failed[track.id] = track
        }
        waiting = []
    }
}
