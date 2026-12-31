import Foundation

/// How far an import is.
struct ImportProgress: Equatable, Codable {
    var done = 0
    var total = 0
    var found = 0
    var existing = 0
    var songsPerSecond = 0.0
    var playlist: String?
    var listNumber = 0
    var listCount = 0
    var phase: ImportPhase = .running
    var retryCount = 0
    // Retry buttons cover unfinished searches from all jobs. The report covers this job only.
    var incompleteRetryCount: Int?
    var incompleteCount: Int?

    var incomplete: Int { incompleteCount ?? 0 }
    var missing: Int { max(0, done - found - incomplete) }
    var remaining: Int { max(0, total - done) }
    var eta: TimeInterval? { songsPerSecond > 0 ? Double(remaining) / songsPerSecond : nil }
    var canResume: Bool { [.paused, .interrupted, .offline, .rateLimited, .failed].contains(phase) && remaining > 0 }
    var canRetry: Bool { (phase == .completed || phase == .cancelled) && retryCount > 0 }

    var share: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }
}

/// Why an import ended before its last song. Everything up to there is in the library.
enum ImportStop: Equatable {
    case cancelled, offline, rateLimited
}

/// Looks for hundreds of songs in small portions. Every portion is saved before the next one starts, so a lost
/// connection, a closed app or a tap on "Cancel" takes nothing away that was already found.
enum BulkImport {
    /// Songs of one portion, for lists that are saved without a search too.
    nonisolated static let portion = 20

    struct Pace {
        /// Questions at the same time. Deezer allows 50 in 5 seconds.
        var parallel = 4
        /// Between two portions.
        var pause: Duration = .zero
        /// Before the songs that a server refused are asked for once more.
        var cooldown: Duration = .seconds(15)
    }

    /// - Parameters:
    ///   - progress: Called after every song.
    ///   - save: Receives the songs of one portion in the order of the list, never an empty one.
    /// - Returns: Nil when the list was gone through to its end.
    /// - Throws: When nothing at all was found, the reason. Also every error of `save`.
    @MainActor static func run(
        _ lines: [SongLine], pace: Pace = Pace(), find: @escaping @Sendable (SongLine) async throws -> OnlineTrack,
        progress: @escaping @MainActor (ImportProgress) -> Void, save: @escaping @MainActor ([OnlineTrack]) async throws -> Void
    ) async throws -> ImportStop? {
        var state = ImportProgress(total: lines.count)
        var problem: Error?
        progress(state)

        for start in stride(from: 0, to: lines.count, by: portion) {
            if start > 0 { try? await Task.sleep(for: pace.pause) }
            if Task.isCancelled { return try end(.cancelled, state, CancellationError()) }

            let part = Array(lines[start..<min(start + portion, lines.count)])
            var answers = try await ask(part, pace, find) { isFound in
                state.done += 1
                if isFound { state.found += 1 }
                progress(state)
            }
            let refused = answers.indices.filter { isRateLimited(answers[$0]) }
            if !refused.isEmpty, !Task.isCancelled {
                try? await Task.sleep(for: pace.cooldown)
                let second = try await ask(refused.map { part[$0] }, pace, find) { isFound in
                    if isFound { state.found += 1 }
                    progress(state)
                }
                for (place, answer) in zip(refused, second) { answers[place] = answer }
            }

            let tracks = answers.compactMap { try? $0.get() }
            // A task of its own: "Cancel" must not get in the way of what this portion has found.
            if !tracks.isEmpty { try await Task { try await save(tracks) }.value }
            if Task.isCancelled { return try end(.cancelled, state, CancellationError()) }
            // One refused song is bad luck. When all of them are, the next portion would not fare better.
            let errors = answers.compactMap(error)
            if errors.count == part.count, let first = errors.first {
                if errors.allSatisfy(isOffline) { return try end(.offline, state, first) }
                if errors.allSatisfy({ $0 as? OnlineFailure == .rateLimited }) { return try end(.rateLimited, state, first) }
            }
            problem = problem ?? errors.first { $0 as? OnlineFailure != .noMatch }
        }
        // Without any song, the reason matters: a server that does not answer, or no such songs.
        if state.found == 0 { throw problem ?? PlaylistImportFailure.empty }
        return nil
    }

    /// The connection of the device is gone, not that of a single server.
    nonisolated static func isOffline(_ error: Error) -> Bool {
        guard let code = (error as? URLError)?.code else { return false }
        return [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff].contains(code)
    }

    private static func end(_ stop: ImportStop, _ state: ImportProgress, _ error: Error) throws -> ImportStop {
        guard state.found > 0 else { throw error }
        return stop
    }

    @MainActor private static func ask(
        _ lines: [SongLine], _ pace: Pace, _ find: @escaping @Sendable (SongLine) async throws -> OnlineTrack,
        answered: @escaping @MainActor (Bool) -> Void
    ) async throws -> [Result<OnlineTrack, Error>] {
        try await lines.concurrentMap(limit: pace.parallel) { line in
            let answer = await Result { try await find(line) }
            await answered((try? answer.get()) != nil)
            return answer
        }
    }

    private static func error(_ answer: Result<OnlineTrack, Error>) -> Error? {
        if case .failure(let error) = answer { return error }
        return nil
    }

    private static func isRateLimited(_ answer: Result<OnlineTrack, Error>) -> Bool {
        error(answer) as? OnlineFailure == .rateLimited
    }
}
