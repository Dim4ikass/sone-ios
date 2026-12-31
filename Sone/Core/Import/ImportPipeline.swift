import Foundation

extension BulkImport {
    /// Fresh requests are bounded independently of the size of the XML or the number of repeated entries.
    /// The provider limiter still owns each site's actual request budget and interactive priority.
    private struct Window {
        var lanes = 6

        mutating func record(_ count: Int, elapsed: TimeInterval, constrained: Bool) {
            guard count > 0 else { return }
            let seconds = elapsed / Double(count)
            if constrained || seconds > 1 { lanes = max(2, lanes / 2) }
            else if seconds < 0.35 { lanes = min(12, lanes + 1) }
        }
    }

    /// The same path is used by the app and by the offline benchmark with a simulated catalog.
    static func process(
        _ initial: ImportJob, in db: LibraryDatabase,
        find: @escaping @Sendable (SongLine) async throws -> OnlineTrack = SongMatcher.find,
        constrained: @escaping @MainActor () -> Bool = { false },
        progress: @escaping @MainActor (ImportProgress) -> Void = { _ in }
    ) async throws -> ImportJob {
        var job = initial
        var window = Window()
        let started = Date()
        var lastUpdate = Date.distantPast
        while job.progress.phase == .running {
            try Task.checkCancellation()
            let packet = try await db.importPacket(job)
            let keyed = packet.entries.map { entry in entry.line.map { ($0.importKey, $0) } }
            let unique = Dictionary(keyed.compactMap { $0 }, uniquingKeysWith: { first, _ in first })
            var hits = try await db.importLookup(unique)
            let limited = await constrained()
            let parallel = limited ? 2 : window.lanes
            var requests: [(String, SongLine)] = []
            var keys = Set<String>()
            var count = 0
            // A warm portion can be written in full. An uncached portion checkpoints after two waves.
            for item in keyed {
                if let (key, line) = item {
                    if hits[key] == nil, keys.insert(key).inserted {
                        if requests.count == parallel * 2 { break }
                        requests.append((key, line))
                    }
                }
                count += 1
            }
            // Resuming within a list must show running before the first catalog request.
            if lastUpdate == .distantPast ||
                (packet.number != job.progress.listNumber && Date().timeIntervalSince(lastUpdate) >= 0.3) {
                var step = job.progress
                step.playlist = packet.key == nil ? nil : packet.title
                step.listNumber = packet.number
                await progress(step)
                lastUpdate = Date()
            }
            try Task.checkCancellation()
            if !requests.isEmpty {
                let sent = Date()
                let answers = try await requests.concurrentMap(limit: parallel) { pair -> ImportAnswer in
                    do {
                        try Task.checkCancellation()
                        return .online(try await find(pair.1))
                    } catch {
                        return failure(error)
                    }
                }
                for (request, answer) in zip(requests, answers) { hits[request.0] = answer }
                window.record(requests.count, elapsed: Date().timeIntervalSince(sent), constrained: limited)
            }
            let answers = try packet.entries.prefix(count).enumerated().map { index, entry -> ImportAnswer in
                if let track = entry.track { return .online(track) }
                guard let key = keyed[index]?.0, let answer = hits[key] else { throw LibraryFailure.invalid }
                if case .deferred(_, true) = answer, (entry.catalogFailures ?? 0) >= 3 { return .missing }
                return answer
            }
            let seconds = Date().timeIntervalSince(started)
            let advanced = answers.reduce(0) { count, answer in
                if case .deferred = answer { return count }
                return count + 1
            }
            let rate = Double(job.progress.done + advanced - initial.progress.done) / max(seconds, 0.001)
            job = try await db.commitImport(job, packet: packet, answers: answers, searches: requests.count, speed: rate)
            let now = Date()
            if job.progress.phase != .running || now.timeIntervalSince(lastUpdate) >= 0.3 {
                await progress(job.progress)
                lastUpdate = now
            }
        }
        return job
    }

    private static func failure(_ error: Error) -> ImportAnswer {
        if Task.isCancelled || error is CancellationError { return .deferred(.interrupted) }
        if let network = error as? URLError {
            switch network.code {
            case .cancelled: return .deferred(.interrupted)
            // Replaying the same invalid request cannot help. Keep it for an explicit sparse retry.
            case .badURL, .unsupportedURL:
                return .missing
            // A broken response, authentication or trust failure belongs to the endpoint.
            // Retry within the catalog budget without relaxing the transport policy.
            case .httpTooManyRedirects, .redirectToNonExistentLocation,
                 .badServerResponse, .cannotDecodeRawData, .cannotDecodeContentData, .cannotParseResponse,
                 .dataLengthExceedsMaximum, .userAuthenticationRequired,
                 .appTransportSecurityRequiresSecureConnection, .secureConnectionFailed,
                 .serverCertificateHasBadDate, .serverCertificateUntrusted, .serverCertificateHasUnknownRoot,
                 .serverCertificateNotYetValid, .clientCertificateRejected, .clientCertificateRequired:
                break
            default: return .deferred(.offline)
            }
        }
        if let service = error as? OnlineFailure {
            switch service {
            case .noMatch, .unavailable: return .missing
            case .rateLimited, .refused(429): return .deferred(.rateLimited)
            case .refused(let code) where (400...499).contains(code) && code != 408: return .missing
            default: break
            }
        }
        return .deferred(.rateLimited, catalogFailure: true)
    }
}
