import Foundation

/// Stands between the app and the sites that block whoever asks too much. `HTTP` sends every request to YouTube, Deezer and
/// SoundCloud through it, the audio itself comes from other servers and is not held back.
///
/// Each site has its own places for requests at the same time. Long lists (imports, mixes, covers, the cache for Wi-Fi) run
/// inside of `RequestLimiter.bulk`: they keep a distance between their requests, leave one place free and
/// let everything pass that the user is waiting for. A refusal or a timeout is tried again, later every time.
actor RequestLimiter {
    enum Provider: CaseIterable {
        case youtube, deezer, soundcloud

        /// Nil for all other servers.
        init?(_ url: URL?) {
            guard let host = url?.host?.lowercased() else { return nil }
            let site = Self.allCases.first { host == "\($0).com" || host.hasSuffix(".\($0).com") }
            guard let site else { return nil }
            self = site
        }
    }

    struct Policy {
        let parallel: Int
        /// Between the starts of two requests of long lists.
        let bulkInterval: Duration

        /// Deezer allows 50 requests in 5 seconds. The others do not name a number.
        static func standard(_ provider: Provider) -> Policy {
            switch provider {
            case .youtube: return Policy(parallel: 4, bulkInterval: .milliseconds(250))
            case .deezer: return Policy(parallel: 6, bulkInterval: .milliseconds(120))
            case .soundcloud: return Policy(parallel: 4, bulkInterval: .milliseconds(250))
            }
        }
    }

    private struct Waiter {
        let id: Int
        let isBulk: Bool
        let continuation: CheckedContinuation<Void, Error>
    }

    private struct Lane {
        var running = 0
        var waiting: [Waiter] = []
        var nextBulk = ContinuousClock.now
        /// After a refusal nobody asks this site before that time.
        var pausedUntil = ContinuousClock.now
        var allowance = 2
        var successes = 0
    }

    static let shared = RequestLimiter(limitKey: "sone.catalogue.retryAfter.v1")

    /// True inside of a long list, also for the tasks that it starts.
    @TaskLocal static var isBulk = false

    /// Every task that `start` creates counts as a long list. Not async, so that the compiler never picks the async form of
    /// `withValue`.
    static func bulk<T>(_ start: () -> T) -> T { $isBulk.withValue(true, operation: start) }

    private static let longestWait = 30.0

    private let policy: @Sendable (Provider) -> Policy
    /// One second, shorter only in tests.
    private let unit: Duration
    private let limitKey: String?
    private let log: @Sendable (LogEntry.Level, String) -> Void
    private var lanes: [Provider: Lane] = [:]
    private var lastID = 0

    init(
        policy: @escaping @Sendable (Provider) -> Policy = { Policy.standard($0) }, unit: Duration = .seconds(1),
        limitKey: String? = nil,
        log: @escaping @Sendable (LogEntry.Level, String) -> Void = { DiagnosticLog.shared.add($0, .network, $1) }
    ) {
        self.policy = policy
        self.unit = unit
        self.log = log
        self.limitKey = limitKey
        // A restart must not bypass a server's Retry-After. Only store the deadline per service.
        if let limitKey {
            for provider in Provider.allCases {
                let key = "\(limitKey).\(provider)"
                let deadline = UserDefaults.standard.double(forKey: key)
                guard deadline > 0 else { continue }
                let remaining = deadline - Date().timeIntervalSince1970
                if remaining > 0 {
                    lanes[provider, default: Lane()].pausedUntil = .now + .seconds(min(remaining, 3_155_760_000))
                } else { UserDefaults.standard.removeObject(forKey: key) }
            }
        }
    }

    // MARK: - Rules

    static func retryAfter(_ field: String?, now: Date = Date()) -> Duration? {
        guard let text = field?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        if let seconds = Int(text), seconds >= 0 { return .seconds(min(seconds, 3_155_760_000)) }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.timeZone = TimeZone(secondsFromGMT: 0)
        parser.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        guard let date = parser.date(from: text), date > now else { return nil }
        return .seconds(date.timeIntervalSince(now))
    }

    func deferRequests(to provider: Provider, for wait: Duration, serverLimit: Bool = true) {
        let until = ContinuousClock.now + wait
        if serverLimit, let limitKey {
            let key = "\(limitKey).\(provider)"
            let deadline = Date().timeIntervalSince1970 + wait / .seconds(1)
            if deadline > UserDefaults.standard.double(forKey: key) {
                UserDefaults.standard.set(deadline, forKey: key)
            }
        }
        if lanes[provider, default: Lane()].pausedUntil < until {
            lanes[provider, default: Lane()].pausedUntil = until
        }
    }

    /// How often a request is sent at most. 1 for everything that a second attempt would not change.
    static func attempts(after error: Error, isBulk: Bool) -> Int {
        switch error {
        case OnlineFailure.rateLimited, OnlineFailure.refused(500...599):
            return isBulk ? 5 : 3
        case let error as URLError:
            switch error.code {
            case .timedOut, .networkConnectionLost, .cannotConnectToHost: return isBulk ? 3 : 2
            // After the app was asleep in the background, the connection needs a moment.
            case .notConnectedToInternet: return isBulk ? 3 : 1
            default: return 1
            }
        default:
            return 1
        }
    }

    /// - Parameter jitter: From 0 to 1. Keeps requests apart that were refused together.
    static func backoff(attempt: Int, jitter: Double) -> Duration {
        .seconds(min(longestWait, pow(2, Double(attempt - 1))) * (1 + jitter / 4))
    }

    // MARK: - Requests

    func run<T: Sendable>(
        _ provider: Provider, isBulk: Bool = RequestLimiter.isBulk, _ work: @Sendable () async throws -> T
    ) async throws -> T {
        var attempt = 1
        while true {
            let result = try await once(provider, isBulk, work)
            guard case .failure(let error) = result else { return try result.get() }
            guard !Task.isCancelled else { throw error }
            guard attempt < Self.attempts(after: error, isBulk: isBulk) else {
                if !(error is CancellationError) { log(.warning, "\(provider): \(DiagnosticLog.describe(error))") }
                throw error
            }
            let delay = unit * (Self.backoff(attempt: attempt, jitter: .random(in: 0...1)) / Duration.seconds(1))
            if error as? OnlineFailure == .rateLimited {
                deferRequests(to: provider, for: delay, serverLimit: false)
                log(.info, "\(provider): too many requests, waiting")
            }
            try await Task.sleep(for: delay)
            attempt += 1
        }
    }

    private func once<T: Sendable>(
        _ provider: Provider, _ isBulk: Bool, _ work: @Sendable () async throws -> T
    ) async throws -> Result<T, Error> {
        try await enter(provider, isBulk)
        defer { leave(provider) }
        // Recheck after waking. A concurrent 429 can extend the pause, and queued requests
        // must still keep their spacing when a suspended process wakes up.
        while true {
            let lane = lanes[provider, default: Lane()]
            let turn = isBulk ? max(lane.nextBulk, lane.pausedUntil) : lane.pausedUntil
            if turn <= .now { break }
            try await Task.sleep(until: turn, clock: .continuous)
        }
        try Task.checkCancellation()
        let start = ContinuousClock.now
        if isBulk { lanes[provider, default: Lane()].nextBulk = start + policy(provider).bulkInterval }
        let result = await Result { try await work() }
        if isBulk {
            var lane = lanes[provider, default: Lane()]
            if case .success = result, start.duration(to: .now) < .milliseconds(2500) {
                lane.successes += 1
                if lane.successes >= lane.allowance * 2 {
                    lane.allowance = min(policy(provider).parallel, lane.allowance + 1)
                    lane.successes = 0
                }
            } else {
                lane.allowance = max(1, lane.allowance / 2)
                lane.successes = 0
            }
            lanes[provider] = lane
        }
        return result
    }

    // MARK: - Places

    private func hasRoom(_ provider: Provider, isBulk: Bool) -> Bool {
        let parallel = policy(provider).parallel
        let lane = lanes[provider, default: Lane()]
        return lane.running < (isBulk ? max(1, min(lane.allowance, parallel - 1)) : parallel)
    }

    private func enter(_ provider: Provider, _ isBulk: Bool) async throws {
        try Task.checkCancellation()
        // Whoever waits already could go first if there was room, so nobody is overtaken here.
        if hasRoom(provider, isBulk: isBulk) {
            lanes[provider, default: Lane()].running += 1
            return
        }
        lastID += 1
        let id = lastID
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                guard !Task.isCancelled else { return continuation.resume(throwing: CancellationError()) }
                lanes[provider, default: Lane()].waiting.append(Waiter(id: id, isBulk: isBulk, continuation: continuation))
            }
        } onCancel: {
            Task { await self.giveUp(id, at: provider) }
        }
    }

    private func leave(_ provider: Provider) {
        lanes[provider, default: Lane()].running -= 1
        // The user first, then the lists, each in the order in which they came.
        for isBulk in [false, true] {
            while hasRoom(provider, isBulk: isBulk),
                  let place = lanes[provider]?.waiting.firstIndex(where: { $0.isBulk == isBulk }) {
                lanes[provider, default: Lane()].running += 1
                lanes[provider]?.waiting.remove(at: place).continuation.resume()
            }
        }
    }

    private func giveUp(_ id: Int, at provider: Provider) {
        guard let place = lanes[provider]?.waiting.firstIndex(where: { $0.id == id }) else { return }
        lanes[provider]?.waiting.remove(at: place).continuation.resume(throwing: CancellationError())
    }
}
