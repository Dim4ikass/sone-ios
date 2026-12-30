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
    @Published private(set) var downloadBytesReceived: Int64 = 0
    @Published private(set) var downloadBytesTotal: Int64 = 0
    @Published private(set) var downloadBytesPerSecond: Int64 = 0
    @Published private(set) var failed: [Track.ID: Track] = [:]
    /// The part of `failed` for which the limit of the user leaves no room.
    @Published private(set) var overLimit: Set<Track.ID> = []
    /// How much the downloads may take. `OfflineStorage` reads the saved value and enforces it.
    @Published var quota = OfflineQuota.stored() { didSet { quota.save() } }

    /// Songs were added to the device or deleted from it.
    var onChange: (() async -> Void)?
    /// Nothing waits or loads anymore. Gets the number of songs that have arrived since the last time.
    var onFinish: ((Int) -> Void)?
    /// Comes instead of `onFinish` when songs did not fit under the limit.
    var onLimit: (() -> Void)?

    /// The mobile network is not allowed, so the songs wait for Wi-Fi.
    var mayLoad: () -> Bool = { true }
    /// Songs have to wait for Wi-Fi.
    var onWait: (() -> Void)?

    private struct Run {
        let track: Track
        let token: UUID
        let task: Task<Void, Never>
        var received: Int64 = 0
        var total: Int64 = 0
        var rate: Int64 = 0
        var nextSample: TimeInterval = 0
    }

    private static let parallel = 2
    private var waiting: [Track] = []
    private var individual: Set<Track.ID> = []
    private var automatic: Set<Track.ID> = []
    private var running: [Track.ID: Run] = [:]
    private var arrived = 0
    private var hasHitLimit = false
    private let db = LibraryDatabase.shared

    // MARK: - Commands

    /// Files of the user are on the device already and are left out.
    func download(_ tracks: [Track], background: Bool = false) {
        for track in tracks where track.site != nil && !active.contains(track.id) {
            forgetFailure(of: track.id)
            active.insert(track.id)
            meter.set(0, of: track.id)
            if background { automatic.insert(track.id) }
            if tracks.count == 1 && !background {
                individual.insert(track.id)
                waiting.insert(track, at: 0)
            } else {
                waiting.append(track)
            }
        }
        if !background, !waiting.isEmpty, !mayLoad() { onWait?() }
        startNext()
    }

    /// Call when the network or the setting has changed. What is loading goes back into the row, or the row moves on.
    func networkDidChange() {
        let allowed = mayLoad()
        let wifi = NetworkStatus.shared.isUnmeteredWiFi
        let stopped = running.values.filter { !allowed || (!wifi && automatic.contains($0.track.id)) }
        for run in stopped {
            run.task.cancel()
            running[run.track.id] = nil
            meter.set(0, of: run.track.id)
        }
        waiting.insert(contentsOf: stopped.map(\.track), at: 0)
        if !stopped.isEmpty { updateTotals() }
        if stopped.contains(where: { !automatic.contains($0.track.id) }) { onWait?() }
        startNext()
    }

    func cancelAutomatic(except keep: Set<Track.ID> = []) {
        let removed = automatic.subtracting(keep)
        if !removed.isEmpty { cancel(removed) }
    }

    func cancel(_ ids: Set<Track.ID>) {
        waiting.removeAll { ids.contains($0.id) }
        for id in ids {
            running.removeValue(forKey: id)?.task.cancel()
            end(id)
            forgetFailure(of: id)
        }
        // Whoever stops a download does not wait for a message.
        if waiting.isEmpty, running.isEmpty {
            arrived = 0
            hasHitLimit = false
        }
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
        overLimit = []
        quota = .unlimited
        await OfflineStorage.shared.clear()
    }

    // MARK: - Work

    private func startNext() {
        while running.count < Self.parallel, !waiting.isEmpty, mayLoad() {
            let index = waiting.firstIndex { !automatic.contains($0.id) }
            // Leave a slot free for a song requested by hand.
            guard index != nil || (NetworkStatus.shared.isUnmeteredWiFi &&
                !running.keys.contains(where: automatic.contains)) else { return }
            let track = waiting.remove(at: index ?? 0)
            let token = UUID()
            let task = RequestLimiter.$isBulk.withValue(!individual.contains(track.id)) {
                Task { [weak self] in
                    let result = await Result { try await self?.load(track, token: token) }
                    await self?.finish(track, token: token, result)
                }
            }
            running[track.id] = Run(track: track, token: token, task: task)
        }
    }

    private func load(_ track: Track, token: UUID) async throws {
        let url = try await OfflineStorage.shared.save(track) { [weak self] received, total, elapsed in
            Task { @MainActor in self?.show(received, total, elapsed, of: track.id, token: token) }
        }
        // `delete` may have removed the file in the meantime. The library must not remember it then.
        guard OfflineStorage.file(for: track) != nil else { return }
        try await db.saveDownload(url, of: track.id)
    }

    private func show(_ bytes: Int64, _ total: Int64, _ elapsed: TimeInterval, of id: Track.ID, token: UUID) {
        guard var run = running[id], run.token == token, total > 0 else { return }
        meter.advance(to: Double(bytes) / Double(total), of: id)
        guard elapsed >= run.nextSample || bytes == total else { return }
        run.received = bytes
        run.total = total
        run.rate = elapsed > 0.1 ? Int64(Double(bytes) / elapsed) : 0
        run.nextSample = elapsed + 0.75
        running[id] = run
        updateTotals()
    }

    private func updateTotals() {
        let bytes = running.values.reduce(Int64(0)) { $0 + $1.received }
        let total = running.values.reduce(Int64(0)) { $0 + $1.total }
        let rate = running.values.reduce(Int64(0)) { $0 + $1.rate }
        if downloadBytesReceived != bytes { downloadBytesReceived = bytes }
        if downloadBytesTotal != total { downloadBytesTotal = total }
        if downloadBytesPerSecond != rate { downloadBytesPerSecond = rate }
    }

    private func end(_ id: Track.ID) {
        individual.remove(id)
        automatic.remove(id)
        if active.contains(id) { active.remove(id) }
        meter.set(nil, of: id)
        if downloadBytesTotal > 0 { updateTotals() }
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
            if let full = error as? OfflineQuotaExceeded { refuse(track, isFull: full.isFull) }
        } else {
            arrived += 1
        }
        startNext()
        guard waiting.isEmpty, running.isEmpty else { return }
        // Only one message fits on the screen, and the missing room is the one that needs the user.
        if hasHitLimit {
            onLimit?()
        } else if arrived > 0 {
            onFinish?(arrived)
        }
        hasHitLimit = false
        arrived = 0
    }

    /// Duration does not determine file size. Only stop the queue when the storage is full.
    private func refuse(_ track: Track, isFull: Bool) {
        overLimit.insert(track.id)
        hasHitLimit = true
        if isFull {
            let lost = failWaiting()
            overLimit.formUnion(lost)
        }
    }

    private func forgetFailure(of id: Track.ID) {
        guard failed[id] != nil else { return }
        failed[id] = nil
        overLimit.remove(id)
    }

    /// Without a connection or without room, these would fail as well, only later. Returns their IDs.
    @discardableResult
    private func failWaiting(where isLost: (Track) -> Bool = { _ in true }) -> [Track.ID] {
        let lost = waiting.filter(isLost)
        waiting.removeAll(where: isLost)
        for track in lost {
            end(track.id)
            failed[track.id] = track
        }
        return lost.map(\.id)
    }
}
