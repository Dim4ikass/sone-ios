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

    private static let calm: TimeInterval = 2.5, patience: TimeInterval = 15, pullPause: TimeInterval = 8
    private static let defaultPollPause: TimeInterval = 25, quickResumePause: TimeInterval = 5, resumePause: TimeInterval = 30
    private static let changedKey = "sync.changedAt", dismissedKey = "sync.dismissedResume"
    private let defaults: UserDefaults, device: String, library: LibraryDatabase
    private let send: SyncClient.Transport, now: () -> Date
    private let pollPause: TimeInterval, changePause: TimeInterval
    private var isAwake = false, isActive = true, isResumeUrgent = false, failures = 0
    private var task: Task<Void, Never>?, timer: Task<Void, Never>?, pollTask: Task<Void, Never>?
    private var firstChange: Date?
    private var lastChange = Date.distantPast, lastRound = Date.distantPast, lastResume = Date.distantPast

    /// - Parameters: Other ones only for tests.
    init(
        defaults: UserDefaults = .standard, library: LibraryDatabase = .shared,
        send: @escaping SyncClient.Transport = { try await HTTP.exchange($0) },
        now: @escaping () -> Date = Date.init, pollPause: TimeInterval? = nil, changePause: TimeInterval? = nil
    ) {
        self.defaults = defaults; self.library = library; self.send = send; self.now = now
        self.pollPause = pollPause ?? Self.defaultPollPause; self.changePause = changePause ?? Self.calm
        account = SyncAccount.load(from: defaults); device = SyncAccount.device(in: defaults)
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
        if account == nil { SyncKeychain.save(nil) } else { await retry(); updatePolling() }
    }

    private func retry() async {
        try? await library.sync(device) { try $0.retryRejected() }
        start(onlyChanges: false)
    }

    /// Starts active-only polling and pulls on foreground return; stops polling in `.inactive`/`.background`.
    func setActive(_ active: Bool) {
        let returning = !isActive && active
        isActive = active
        guard active else { return stopPolling() }
        // A failed background flush has no retry timer and polling waits for a successful retry.
        if returning && failures > 0 { start(onlyChanges: false) } else { pull() }
        updatePolling()
    }

    /// Pulls new items if the shared 8 s cooldown has elapsed.
    func pull() {
        guard isAwake, isActive, now().timeIntervalSince(lastRound) >= Self.pullPause else { return }
        start(onlyChanges: false)
    }

    func networkDidChange() {
        if status == .offline || status == .failed { start(onlyChanges: false); updatePolling() }
    }

    /// Something was changed here, maybe. A round that finds no change asks nobody.
    func changed(playback: Bool = false) {
        guard account != nil else { return }
        if playback { isResumeUrgent = true }
        let time = now()
        guard playback || time.timeIntervalSince(lastChange) > 0.5 else { return }
        lastChange = time
        if isAwake { defaults.set(time.timeIntervalSince1970, forKey: Self.changedKey) }
        let first = firstChange ?? time; firstChange = first
        guard failures == 0 else { return }
        schedule(in: min(changePause, max(0, Self.patience - time.timeIntervalSince(first))), onlyChanges: true)
    }

    /// The app goes to the background and may end there. Returns when everything is sent that may be sent now.
    func finishChanges() async {
        isResumeUrgent = true; await task?.value
        start(onlyChanges: true); await task?.value
    }

    private func stopPolling() { pollTask?.cancel(); pollTask = nil }

    private func updatePolling() {
        guard isActive, isAwake, let account, !account.isRevoked else { return stopPolling() }
        guard pollTask == nil else { return }
        let interval = pollPause
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.isActive else { return }
                let remaining = interval - self.now().timeIntervalSince(self.lastRound)
                let delay = self.failures == 0 && remaining > 0 ? max(0.005, remaining) : interval
                guard (try? await Task.sleep(for: .seconds(delay))) != nil else { return }
                guard self.isActive, !Task.isCancelled else { return }
                if let running = self.task { await running.value; continue }
                if self.failures == 0, self.now().timeIntervalSince(self.lastRound) >= interval {
                    self.start(onlyChanges: false); await self.task?.value
                }
            }
        }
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
        guard task == nil else { if isActive { schedule(in: changePause, onlyChanges: onlyChanges) }; return }
        timer?.cancel(); firstChange = nil
        guard let token = SyncKeychain.token, let server = SyncServer(address: account.url.absoluteString, token: token) else {
            return revoke()
        }
        let isQuiet = onlyChanges && failures == 0
        task = Task { [weak self, device, library, send] in
            await self?.round(SyncCycle(client: SyncClient(server: server, device: device, send: send), library: library), onlyChanges: isQuiet)
            self?.task = nil
        }
    }

    // MARK: - One round

    private func round(_ cycle: SyncCycle, onlyChanges: Bool) async {
        guard var local = read?() else { return }
        let time = now()
        let changedAt = defaults.object(forKey: Self.changedKey) as? Double
        local.changedAt = changedAt.map(Date.init(timeIntervalSince1970:))
        if local.resume != nil {
            let rest = (isResumeUrgent ? Self.quickResumePause : Self.resumePause) - time.timeIntervalSince(lastResume)
            if rest > 0 { local.resume = nil; if isActive { schedule(in: rest, onlyChanges: true) } }
            else { lastResume = time; isResumeUrgent = false }
        } else { isResumeUrgent = false }
        do {
            let hasChanges = try await cycle.capture(local)
            if defaults.object(forKey: Self.changedKey) as? Double == changedAt { defaults.removeObject(forKey: Self.changedKey) }
            guard hasChanges || !onlyChanges else { return }
            lastRound = now(); status = .syncing
            let outcome = try await cycle.exchange(local)
            try Task.checkCancellation()
            try await cycle.confirm(show?(outcome, local) ?? [:])
            offer(outcome.resume)
            failures = 0; account?.lastSync = now(); SyncAccount.save(account, to: defaults); status = .idle
            if !outcome.changed.isEmpty { await onChange?(outcome.changed) }
        } catch { fail(error) }
    }

    private func fail(_ error: Error) {
        guard !Task.isCancelled, !(error is CancellationError) else { return status = .idle }
        if error as? SyncFailure == .unauthorized { return revoke() }
        failures += 1
        status = error is URLError ? .offline : .failed
        // Without internet nothing is broken.
        if status == .failed { DiagnosticLog.shared.add(.warning, .sync, DiagnosticLog.describe(error)) }
        if isActive { schedule(in: Self.pause(after: failures), onlyChanges: false) }
    }

    private func revoke() {
        timer?.cancel(); stopPolling()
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
            updatePolling()
            if error as? SyncFailure == .unauthorized { return .syncTokenRefused }
            DiagnosticLog.shared.add(.warning, .sync, "connect: \(DiagnosticLog.describe(error))")
            return error is URLError ? .errorOffline : .syncServerFailed
        }
        isAwake = true
        start(onlyChanges: false)
        updatePolling()
        return nil
    }

    func syncNow() async {
        guard account != nil, status != .syncing else { return }
        // Whoever asks wants to know whether the token works again.
        account?.isRevoked = false
        failures = 0
        await retry()
        updatePolling()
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
        timer?.cancel(); stopPolling()
        firstChange = nil; failures = 0
        task?.cancel(); await task?.value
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
