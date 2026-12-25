import Combine
import Foundation

/// Decides when to sync, and tells the interface how it went. The work itself is `SyncCycle`.
@MainActor
final class SyncService: ObservableObject {
    enum Status: Equatable {
        case idle, syncing, offline, failed, revoked
    }

    /// Nil while this device is connected to no profile.
    @Published private(set) var account: SyncAccount?
    @Published private(set) var status = Status.idle
    /// Another device was the last one to play something.
    @Published private(set) var resume: SyncResume?

    /// What lies outside of the library.
    var read: (() -> SyncLocal)?
    /// Hands over what the stores should show and what they showed when the round began. Returns what they show now, without
    /// the stores that the user has changed in the meantime.
    var show: ((SyncCycle.Outcome, SyncLocal) -> [SyncEntity: [SyncLocal.Record]])?
    var onChange: ((Set<SyncEntity>) async -> Void)?
    /// The user wants to go on here with what another device has played.
    var onResume: ((SyncResume) -> Void)?

    /// A series of changes is sent at once, but does not wait for its end forever.
    private static let calm: TimeInterval = 9
    private static let patience: TimeInterval = 30
    /// Between two rounds that only the return to the app has started, and between two places of playback.
    private static let returnPause: TimeInterval = 60
    private static let resumePause: TimeInterval = 30
    private static let changedKey = "sync.changedAt"
    private static let dismissedKey = "sync.dismissedResume"

    private let defaults: UserDefaults
    private let device: String
    private let library: LibraryDatabase
    private let send: SyncClient.Transport
    private var isAwake = false
    private var task: Task<Void, Never>?
    private var timer: Task<Void, Never>?
    private var firstChange: Date?
    private var lastChange = Date.distantPast
    private var lastRound = Date.distantPast
    private var lastResume = Date.distantPast
    private var failures = 0

    /// - Parameters: Other ones only for tests.
    init(
        defaults: UserDefaults = .standard, library: LibraryDatabase = .shared,
        send: @escaping SyncClient.Transport = { try await HTTP.exchange($0) }
    ) {
        self.defaults = defaults
        self.library = library
        self.send = send
        account = SyncAccount.load(from: defaults)
        device = SyncAccount.device(in: defaults)
        if account?.isRevoked == true { status = .revoked }
    }

    /// 5 s, 30 s, 2 min, then every 10 min.
    nonisolated static func pause(after failures: Int) -> TimeInterval {
        [5, 30, 120][safe: failures - 1] ?? 600
    }

    // MARK: - Schedule

    /// Call when the first screen stands still.
    func wake() async {
        isAwake = true
        // The keychain outlives the app. After it was installed anew nobody needs the old token.
        if account == nil { SyncKeychain.save(nil) } else { await retry() }
    }

    private func retry() async {
        try? await library.sync(device) { try $0.retryRejected() }
        start(onlyChanges: false)
    }

    func didBecomeActive() {
        if Date().timeIntervalSince(lastRound) > Self.returnPause { start(onlyChanges: false) }
    }

    func networkDidChange() {
        if status == .offline || status == .failed { start(onlyChanges: false) }
    }

    /// Something was changed here, maybe. A round that finds no change asks nobody.
    func changed() {
        guard account != nil else { return }
        let now = Date()
        // A slider reports every step.
        guard now.timeIntervalSince(lastChange) > 0.5 else { return }
        lastChange = now
        // During the launch the stores only read what is there. A change of the last launch keeps its time.
        if isAwake { defaults.set(now.timeIntervalSince1970, forKey: Self.changedKey) }
        let first = firstChange ?? now
        firstChange = first
        // After a failure the longer wait counts.
        guard failures == 0 else { return }
        schedule(in: min(Self.calm, max(0, Self.patience - now.timeIntervalSince(first))), onlyChanges: true)
    }

    /// The app goes to the background and may end there. Returns when everything is sent that may be sent now.
    func finishChanges() async {
        // Also without a change: the song has moved on.
        start(onlyChanges: true)
        await task?.value
    }

    private func schedule(in seconds: TimeInterval, onlyChanges: Bool) {
        timer?.cancel()
        timer = Task { [weak self] in
            guard (try? await Task.sleep(for: .seconds(seconds))) != nil else { return }
            self?.start(onlyChanges: onlyChanges)
        }
    }

    private func start(onlyChanges: Bool) {
        guard isAwake, let account, !account.isRevoked else { return }
        guard task == nil else { return schedule(in: Self.calm, onlyChanges: onlyChanges) }
        timer?.cancel()
        firstChange = nil
        guard let token = SyncKeychain.token, let server = SyncServer(address: account.url.absoluteString, token: token) else {
            // A phone that was set up from the copy of another one has the settings, but not the keychain.
            return revoke()
        }
        // After a failure the server has to be asked again, whether something has changed here or not.
        let isQuiet = onlyChanges && failures == 0
        task = Task { [weak self, device, library, send] in
            let client = SyncClient(server: server, device: device, send: send)
            await self?.round(SyncCycle(client: client, library: library), onlyChanges: isQuiet)
            self?.task = nil
        }
    }

    // MARK: - One round

    private func round(_ cycle: SyncCycle, onlyChanges: Bool) async {
        guard var local = read?() else { return }
        let changedAt = defaults.object(forKey: Self.changedKey) as? Double
        local.changedAt = changedAt.map(Date.init(timeIntervalSince1970:))
        if local.resume != nil {
            let rest = Self.resumePause - Date().timeIntervalSince(lastResume)
            if rest > 0 {
                local.resume = nil
                schedule(in: rest, onlyChanges: true)
            } else {
                lastResume = Date()
            }
        }
        do {
            let hasChanges = try await cycle.capture(local)
            if defaults.object(forKey: Self.changedKey) as? Double == changedAt { defaults.removeObject(forKey: Self.changedKey) }
            guard hasChanges || !onlyChanges else { return }
            lastRound = Date()
            status = .syncing
            let outcome = try await cycle.exchange(local)
            try Task.checkCancellation()
            try await cycle.confirm(show?(outcome, local) ?? [:])
            offer(outcome.resume)
            failures = 0
            account?.lastSync = Date()
            SyncAccount.save(account, to: defaults)
            status = .idle
            if !outcome.changed.isEmpty { await onChange?(outcome.changed) }
        } catch {
            fail(error)
        }
    }

    private func fail(_ error: Error) {
        guard !Task.isCancelled, !(error is CancellationError) else { return status = .idle }
        if error as? SyncFailure == .unauthorized { return revoke() }
        failures += 1
        status = error is URLError ? .offline : .failed
        // Without internet nothing is broken.
        if status == .failed { DiagnosticLog.shared.add(.warning, .sync, DiagnosticLog.describe(error)) }
        schedule(in: Self.pause(after: failures), onlyChanges: false)
    }

    private func revoke() {
        timer?.cancel()
        account?.isRevoked = true
        SyncAccount.save(account, to: defaults)
        status = .revoked
        DiagnosticLog.shared.add(.warning, .sync, "token refused")
    }

    // MARK: - Commands of the user

    /// Joins the profile and merges it with the library of this device.
    /// - Returns: Why it did not work, or nil.
    func connect(to server: SyncServer) async -> L10nKey? {
        await stop()
        let old = status
        status = .syncing
        do {
            let profile = try await SyncClient(server: server, device: device, send: send).profile()
            if account?.profileID != profile.id || account?.url != server.url {
                try await library.sync(device) { try $0.clear() }
            }
            guard SyncKeychain.save(server.token) else { throw SyncFailure.unexpected }
            account = SyncAccount(url: server.url, profileID: profile.id, name: profile.name)
            SyncAccount.save(account, to: defaults)
        } catch {
            status = old
            if error as? SyncFailure == .unauthorized { return .syncTokenRefused }
            DiagnosticLog.shared.add(.warning, .sync, "connect: \(DiagnosticLog.describe(error))")
            return error is URLError ? .errorOffline : .syncServerFailed
        }
        isAwake = true
        start(onlyChanges: false)
        return nil
    }

    func syncNow() async {
        guard account != nil, status != .syncing else { return }
        // Whoever asks wants to know whether the token works again.
        account?.isRevoked = false
        failures = 0
        await retry()
    }

    /// Forgets the profile and its token. The library stays as it is.
    func disconnect() async {
        await stop()
        SyncKeychain.save(nil)
        account = nil
        resume = nil
        status = .idle
        SyncAccount.save(nil, to: defaults)
        for key in [Self.changedKey, Self.dismissedKey] { defaults.removeObject(forKey: key) }
        try? await library.sync(device) { try $0.clear() }
    }

    private func stop() async {
        timer?.cancel()
        firstChange = nil
        failures = 0
        task?.cancel()
        await task?.value
        timer?.cancel()
    }

    // MARK: - Playback of another device

    private func offer(_ new: SyncResume?) {
        let dismissed = defaults.object(forKey: Self.dismissedKey) as? Double ?? 0
        let wanted = new.flatMap { Double($0.updatedAt) > dismissed ? $0 : nil }
        if resume != wanted { resume = wanted }
    }

    func takeResume() {
        guard let resume else { return }
        dismissResume()
        onResume?(resume)
    }

    /// The user has taken it, or does not want it.
    func dismissResume() {
        guard let resume else { return }
        defaults.set(Double(resume.updatedAt), forKey: Self.dismissedKey)
        self.resume = nil
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
