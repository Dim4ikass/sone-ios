import Foundation

/// Keeps repairs and skips from going round in circles.
struct RepairLimits {
    static let repairsPerTrack = 2
    static let skipsInARow = 3

    private var repairs: [String: Int] = [:]
    private var skips = 0

    init() {}

    /// Counts the attempt. False when the track had all of its attempts since the launch.
    mutating func mayRepair(_ id: String) -> Bool {
        guard repairs[id, default: 0] < Self.repairsPerTrack else { return false }
        repairs[id, default: 0] += 1
        return true
    }

    /// Counts the skip. False when so many tracks in a row were broken that the reason must be somewhere else.
    mutating func maySkip() -> Bool {
        guard skips < Self.skipsInARow else { return false }
        skips += 1
        return true
    }

    /// A track is heard, or the user has chosen one.
    mutating func didPlay() { skips = 0 }
}

enum LinkRepair {
    /// Only transient connection failures can benefit from reopening the same stream.
    static func reconnectDelay(after error: Error, attempt: Int) -> Int? {
        switch error {
        case let network as URLError:
            guard [.timedOut, .networkConnectionLost, .notConnectedToInternet, .cannotConnectToHost,
                   .cannotFindHost, .dnsLookupFailed].contains(network.code) else { return nil }
        case PlaybackError.offline, OnlineFailure.refused(408), OnlineFailure.refused(500...599): break
        default: return nil
        }
        switch attempt {
        case 0: return 650
        case 1: return 2_000
        case 2: return 5_000
        default: return nil
        }
    }

    /// Difference in length up to which another upload may take the place of a broken one.
    static let tolerance: TimeInterval = 25

    /// The track itself is the problem, not the network and not the device.
    static func isBroken(_ error: Error) -> Bool {
        switch error {
        case let error as OnlineFailure:
            switch error {
            case .unavailable, .noMatch, .unexpected: return true
            case .refused: return error.isExpiredLink
            case .rateLimited: return false
            }
        case let error as PlaybackError: return error == .unreadableSource || error == .notFound
        default: return false
        }
    }

    /// Uploads that can replace a track, the most likely first.
    /// - Parameter refused: Pages that did not work.
    static func candidates(_ found: [OnlineTrack], for track: Track, refused: Set<String>) -> [OnlineTrack] {
        let line = SongLine(artist: track.artist ?? "", title: track.title, duration: track.duration)
        return SongRanking.candidates(
            found, artist: line.artist, title: line.title, duration: line.duration, tolerance: tolerance
        ).filter { song in
            track.source != .online(OnlineReference(site: song.site, id: song.id)) && !refused.contains(song.page)
                && SongMatcher.fits(song, line)
        }
    }
}

/// Looks for another upload of a track that cannot be played any more, and remembers it in the library.
actor LinkRepairer {
    static let shared = LinkRepairer()

    private static let candidatesPerSite = 3

    private var limits = RepairLimits()
    /// Pages that did not work, by the key of the track.
    private var refused: [String: Set<String>] = [:]
    private let log = DiagnosticLog.shared

    private init() {}

    /// True when it makes sense to open the track once more.
    func repair(_ track: Track, after error: Error) async -> Bool {
        guard let key = track.storedKey, LinkRepair.isBroken(error) else { return false }
        guard limits.mayRepair(key) else {
            log.add(.warning, .repair, "\(key): no attempts left")
            return false
        }
        log.add(.info, .repair, "\(key): \(DiagnosticLog.describe(error)), looking for another upload")
        let library = LibraryDatabase.shared
        if let page = try? await library.resolvedPage(of: track.id) { refused[key, default: []].insert(page) }
        // A damaged file must not come back from the cache.
        await AudioStreamCache.shared.remove(track)

        for site in [OnlineSite.youtube, .soundcloud] {
            let found = (try? await OnlineSearch.tracks(SongText.query(track.artist ?? "", track.title), on: site)) ?? []
            let candidates = LinkRepair.candidates(found, for: track, refused: refused[key] ?? [])
            for song in candidates.prefix(Self.candidatesPerSite) {
                do {
                    let duration = try await check(song.page, for: track)
                    try await library.saveResolved(song.page, duration: duration, of: track.id)
                    log.add(.info, .repair, "\(key): replaced by \(song.site.rawValue)")
                    return true
                } catch {
                    guard !Task.isCancelled else { return false }
                    // Whatever is not the fault of the page can work the next time.
                    if LinkRepair.isBroken(error) { refused[key, default: []].insert(song.page) }
                }
            }
            guard !Task.isCancelled else { return false }
        }
        log.add(.error, .repair, "\(key): no replacement")
        return false
    }

    /// Loads the first bytes, because a site can describe a song that it does not hand out.
    private func check(_ page: String, for track: Track) async throws -> TimeInterval {
        var audio = try await SongResolver.audio(ofPage: page, quality: NetworkStatus.shared.streamQuality)
        guard track.duration <= 0 || abs(audio.duration - track.duration) <= LinkRepair.tolerance else {
            throw OnlineFailure.noMatch
        }
        _ = try await audio.load(0..<min(64 * 1024, audio.size))
        return audio.duration
    }
}
