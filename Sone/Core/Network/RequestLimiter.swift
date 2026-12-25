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
    }

    static let shared = RequestLimiter()

    /// True inside of a long list, also for the tasks that it starts.
    @TaskLocal static var isBulk = false

    /// Every task that `start` creates counts as a long list. Not async, so that the compiler never picks the async form of
    /// `withValue`.
    static func bulk<T>(_ start: () -> T) -> T { $isBulk.withValue(true, operation: start) }

    private static let longestWait = 30.0

    private let policy: @Sendable (Provider) -> Policy
    /// One second, shorter only in tests.
    private let unit: Duration
    private let log: @Sendable (LogEntry.Level, String) -> Void
    private var lanes: [Provider: Lane] = [:]
    private var lastID = 0

    init(
        policy: @escaping @Sendable (Provider) -> Policy = { Policy.standard($0) }, unit: Duration = .seconds(1),
        log: @escaping @Sendable (LogEntry.Level, String) -> Void = { DiagnosticLog.shared.add($0, .network, $1) }
    ) {
        self.policy = policy
        self.unit = unit
        self.log = log
    }

    // MARK: - Rules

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
                lanes[provider, default: Lane()].pausedUntil = max(lanes[provider, default: Lane()].pausedUntil, .now + delay)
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
        if isBulk {
            let turn = max(ContinuousClock.now, lanes[provider, default: Lane()].nextBulk)
            lanes[provider, default: Lane()].nextBulk = turn + policy(provider).bulkInterval
            try await Task.sleep(until: turn, clock: .continuous)
        }
        while let end = lanes[provider]?.pausedUntil, end > .now { try await Task.sleep(until: end, clock: .continuous) }
        return await Result { try await work() }
    }

    // MARK: - Places

    private func hasRoom(_ provider: Provider, isBulk: Bool) -> Bool {
        let parallel = policy(provider).parallel
        return lanes[provider, default: Lane()].running < (isBulk ? max(1, parallel - 1) : parallel)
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
