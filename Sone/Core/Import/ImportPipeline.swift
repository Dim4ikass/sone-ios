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
        find: (@Sendable (SongLine) async throws -> OnlineTrack)? = nil,
        sources: [SongMatcher.Source] = SongMatcher.sources(),
        artistPage: (@Sendable (String) async throws -> [OnlineTrack])? = nil,
        constrained: @escaping @MainActor () -> Bool = { false },
        progress: @escaping @MainActor (ImportProgress) -> Void = { _ in }
    ) async throws -> ImportJob {
        var job = initial
        var window = Window()
        var attempted = Set<String>()
        var pageHits: [String: OnlineTrack] = [:]
        var preparedCursor: Int?
        let started = Date()
        var lastUpdate = Date.distantPast
        while job.progress.phase == .running {
            try Task.checkCancellation()
            var packet = try await db.importPacket(job)
            // Report the active list before any catalog requests, including grouped artist searches.
            if lastUpdate == .distantPast ||
                (packet.number != job.progress.listNumber && Date().timeIntervalSince(lastUpdate) >= 0.3) {
                var step = job.progress
                step.playlist = packet.key == nil ? nil : packet.title
                step.listNumber = packet.number
                await progress(step)
                lastUpdate = Date()
            }
            try Task.checkCancellation()
            let now = Date()
            let keyed = packet.entries.map { entry in entry.line.map { ($0.importKey, $0) } }
            let unique = Dictionary(keyed.compactMap { $0 }, uniquingKeysWith: { first, _ in first })
            var sites: [String: Int] = [:]
            if packet.entries.contains(where: { $0.pendingSites != nil }) {
                let all = (1 << sources.count) - 1
                for (entry, item) in zip(packet.entries, keyed) {
                    if let key = item?.0 { sites[key, default: 0] |= entry.pendingSites ?? all }
                }
            }
            var hits = try await db.importLookup(unique)
            let limited = await constrained()
            if let artistPage, !limited, preparedCursor != job.cursor, !job.retrying {
                preparedCursor = job.cursor
                pageHits.removeAll(keepingCapacity: true)
                // A single query can settle several distinct titles from this packet. Never use
                // a missing row as negative evidence. Ordinary title search handles the remainder.
                let pending = unique.values.filter { hits[$0.importKey] == nil && (sites[$0.importKey] ?? 1) & 1 != 0 }
                let groups = Dictionary(grouping: pending, by: \.artist)
                for (artist, lines) in groups where lines.count >= 5 && attempted.count < 768 {
                    guard (2...90).contains(artist.count), !artist.contains("\""),
                          artist.rangeOfCharacter(from: .controlCharacters) == nil,
                          Set(lines.map { $0.title.lowercased() }).count >= 5,
                          attempted.insert(artist).inserted else { continue }
                    try Task.checkCancellation()
                    do {
                        let rows = try await artistPage(artist)
                        let titles = Dictionary(grouping: rows) { $0.title.lowercased() }
                        for line in lines {
                            guard let choices = titles[line.title.lowercased()] else { continue }
                            pageHits[line.importKey] = SongMatcher.exact(choices, for: line)
                        }
                    } catch {
                        try Task.checkCancellation()
                        if error is CancellationError || (error as? URLError)?.code == .cancelled {
                            throw CancellationError()
                        }
                        // The normal search shares both the catalog cooldown and HTTP limiter.
                        break
                    }
                }
            }
            for key in unique.keys where hits[key] == nil {
                if let track = pageHits[key] { hits[key] = .online(track) }
            }
            let parallel = limited ? 2 : window.lanes
            var requests: [(String, SongLine, Int?)] = []
            var keys = Set<String>()
            var count = 0
            // A warm portion can be written in full. An uncached portion checkpoints after two waves.
            for (index, item) in keyed.enumerated() {
                if let (key, line) = item {
                    if hits[key] == nil, let date = packet.entries[index].reviewAfter, date > now {
                        hits[key] = .incomplete()
                    } else if hits[key] == nil, keys.insert(key).inserted {
                        if requests.count == parallel * 2 { break }
                        requests.append((key, line, sites[key]))
                    }
                }
                count += 1
            }
            try Task.checkCancellation()
            if !requests.isEmpty {
                let sent = Date()
                let answers = try await requests.concurrentMap(limit: parallel) { request -> (ImportAnswer, Int?) in
                    do {
                        try Task.checkCancellation()
                        if let find { return (.online(try await find(request.1)), nil) }
                        let match = try await SongMatcher.match(request.1, using: sources, pendingSites: request.2)
                        return (.online(match), nil)
                    } catch {
                        return (failure(error), (error as? SongMatcher.IncompleteSearch)?.pendingSites ?? request.2)
                    }
                }
                for (request, answer) in zip(requests, answers) {
                    hits[request.0] = answer.0
                    if case .missing = answer.0 { sites[request.0] = nil }
                    else { sites[request.0] = answer.1 }
                }
                window.record(requests.count, elapsed: Date().timeIntervalSince(sent), constrained: limited)
            }
            for index in 0..<count {
                if let key = keyed[index]?.0 { packet.entries[index].pendingSites = sites[key] }
            }
            let answers = try packet.entries.prefix(count).enumerated().map { index, entry -> ImportAnswer in
                if let track = entry.track { return .online(track) }
                guard let key = keyed[index]?.0, let answer = hits[key] else { throw LibraryFailure.invalid }
                if case .deferred(_, true) = answer, (entry.catalogFailures ?? 0) >= 3 { return .incomplete() }
                return answer
            }
            let seconds = Date().timeIntervalSince(started)
            let advanced = answers.reduce(0) { count, answer in
                if case .deferred = answer { return count }
                return count + 1
            }
            let rate = Double(job.progress.done + advanced - initial.progress.done) / max(seconds, 0.001)
            job = try await db.commitImport(job, packet: packet, answers: answers, searches: requests.count, speed: rate)
            let committed = Date()
            if job.progress.phase != .running || committed.timeIntervalSince(lastUpdate) >= 0.3 {
                await progress(job.progress)
                lastUpdate = committed
            }
        }
        return job
    }

    private static func failure(_ error: Error) -> ImportAnswer {
        if Task.isCancelled || error is CancellationError { return .deferred(.interrupted) }
        if let partial = error as? SongMatcher.IncompleteSearch {
            return partial.rateLimited ? .deferred(.rateLimited) : .incomplete(partial.retryAfter)
        }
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
            case .noMatch: return .missing
            case .unavailable: return .incomplete()
            case .rateLimited, .refused(429): return .deferred(.rateLimited)
            case .refused(401), .refused(403): return .incomplete()
            case .refused(let code) where (400...499).contains(code) && code != 408: return .missing
            default: break
            }
        }
        return .deferred(.rateLimited, catalogFailure: true)
    }
}
