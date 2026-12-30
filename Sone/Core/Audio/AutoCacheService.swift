import Combine
import Foundation

/// Fills the audio cache with songs that are likely to be played, one at a time and only over Wi-Fi without a data limit.
///
/// Works while the app is on the screen or plays music. The settings stay on this device.
@MainActor
final class AutoCacheService: ObservableObject {
    enum Source: String, CaseIterable {
        case favorites, recent, both
    }

    enum Status {
        case idle, loading, waitsForWiFi, full, done
        /// The sites do not answer. The next change of the network or the library starts it again.
        case stopped
    }

    private enum Key: String, CaseIterable {
        case isOn = "autoCache.isOn"
        case source = "autoCache.source"
        case saveFavorites = "offline.saveFavorites"
    }

    private static let recentCount = 50
    private static let maxFailures = 3

    @Published var saveFavorites: Bool {
        didSet {
            defaults.set(saveFavorites, forKey: Key.saveFavorites.rawValue)
            restart()
        }
    }

    @Published var isOn: Bool {
        didSet {
            defaults.set(isOn, forKey: Key.isOn.rawValue)
            restart()
        }
    }
    @Published var source: Source {
        didSet {
            defaults.set(source.rawValue, forKey: Key.source.rawValue)
            restart()
        }
    }
    @Published private(set) var status = Status.idle

    private let defaults: UserDefaults
    private var work: Task<Void, Never>?
    /// The current run. An older one that was cancelled must not change anything any more.
    private var run = 0
    /// Songs that cannot be loaded, until the next launch.
    private var failed: Set<String> = []
    private var refreshing: Task<Void, Never>?
    /// Nothing is loaded while the app still starts.
    private var isAwake = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        saveFavorites = defaults.bool(forKey: Key.saveFavorites.rawValue)
        isOn = defaults.bool(forKey: Key.isOn.rawValue)
        source = defaults.string(forKey: Key.source.rawValue).flatMap(Source.init(rawValue:)) ?? .both
    }

    /// Call once when the launch is over.
    func wake() {
        isAwake = true
        refresh()
    }

    /// Call when the network has changed.
    func networkDidChange() {
        if NetworkStatus.shared.isUnmeteredWiFi { refresh() } else { restart() }
    }

    /// Call when songs were liked or played. This often happens many times in a row.
    func refreshSoon() {
        guard isAwake, isOn, work == nil, refreshing == nil else { return }
        refreshing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            self?.refreshing = nil
            self?.refresh()
        }
    }

    /// A running download goes on. It looks at the library again after every song.
    func refresh() {
        guard isAwake, isOn, work == nil else { return }
        run += 1
        let run = self.run
        work = RequestLimiter.bulk {
            Task(priority: .background) { [weak self] in await self?.load(run) }
        }
    }

    func reset() {
        saveFavorites = false
        isOn = false
        source = .both
        failed = []
        for key in Key.allCases { defaults.removeObject(forKey: key.rawValue) }
    }

    private func restart() {
        work?.cancel()
        work = nil
        status = .idle
        refresh()
    }

    // MARK: - Work

    private func load(_ run: Int) async {
        var failures = 0
        while true {
            let step = await nextStep()
            guard run == self.run, !Task.isCancelled else { return }
            guard case .load(let song) = step else { return finish(step) }
            if status != .loading { status = .loading }
            do {
                try await AudioStreamCache.shared.cacheAhead(song)
                failures = 0
            } catch {
                guard run == self.run, !Task.isCancelled else { return }
                let key = song.storedKey ?? ""
                DiagnosticLog.shared.add(.warning, .cache, "auto cache, \(key): \(DiagnosticLog.describe(error))")
                failures += 1
                // Another song can work, but not without an answer.
                if LinkRepair.isBroken(error) { failed.insert(key) } else { failures = Self.maxFailures }
                if failures >= Self.maxFailures {
                    work = nil
                    status = .stopped
                    return
                }
            }
        }
    }

    private func finish(_ step: AutoCachePlan.Step) {
        work = nil
        switch step {
        case .load: break
        case .waitForWiFi: status = .waitsForWiFi
        case .full: status = .full
        case .done: status = .done
        }
    }

    private func nextStep() async -> AutoCachePlan.Step {
        let cache = AudioStreamCache.shared
        let library = LibraryDatabase.shared
        // Without an answer of the database nothing is loaded.
        guard let limit = try? await library.cacheLimit(), let stored = try? await cache.storedKeys(),
              let recent = source == .favorites ? [] : try? await library.recentOnlineSongs(limit: Self.recentCount),
              let favorites = source == .recent ? [] : try? await library.favoriteOnlineSongs() else { return .done }
        let plan = AutoCachePlan(limit: limit, used: await cache.usedBytes(), isOnWiFi: NetworkStatus.shared.isUnmeteredWiFi)
        var excluded = failed.union(stored).union(OfflineStorage.storedKeys())
        if saveFavorites {
            let offline = source == .recent ? (try? await library.favoriteOnlineSongs()) ?? [] : favorites
            excluded.formUnion(offline.compactMap(\.storedKey))
        }
        return plan.next(of: recent + favorites, without: excluded)
    }
}

extension LibraryDatabase {
    /// The last one first.
    func favoriteOnlineSongs() throws -> [Track] {
        try open().rows("""
        SELECT \(Self.trackColumns) FROM favorites f JOIN tracks t ON t.id=f.track_id WHERE t.source!='local'
        ORDER BY f.added_at DESC,f.rowid DESC
        """).compactMap(Self.track)
    }

    /// Every song once, the last one first.
    func recentOnlineSongs(limit: Int) throws -> [Track] {
        try open().rows("""
        SELECT \(Self.trackColumns) FROM tracks t JOIN play_history h ON h.track_id=t.id WHERE t.source!='local'
        GROUP BY t.id ORDER BY max(h.started_at) DESC LIMIT CAST(? AS INTEGER)
        """, [String(limit)]).compactMap(Self.track)
    }
}
