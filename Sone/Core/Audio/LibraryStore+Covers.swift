import Foundation

/// Looks for missing covers in the background, a few songs at a time.
extension LibraryStore {
    private static let batch = 12
    private static let parallel = 3
    private static let pauses = 3

    /// The song that lends a playlist its cover.
    func cover(of entries: [PlaylistEntry]) -> Track? { cover(ofSongs: entries.lazy.map(\.trackID)) }

    func cover<IDs: Sequence>(ofSongs ids: IDs) -> Track? where IDs.Element == String {
        var first: Track?
        for id in ids {
            guard let track = data.items[id]?.playable else { continue }
            if track.coverName != nil || track.coverURL != nil { return track }
            if first == nil { first = track }
        }
        return first
    }

    /// Promote visible library items within the existing repair budget. Never queue arbitrary search previews.
    func prioritizeCover(_ track: Track) {
        guard track.site != nil, let current = data.items[track.id]?.playable,
              current.storedKey == track.storedKey, current.coverKey == nil,
              !coverAttempts.contains(track.id), !requestedCovers.contains(track.id) else { return }
        if requestedCovers.count >= Self.batch * 2 { requestedCovers.removeFirst() }
        requestedCovers.append(track.id)
        fillCovers()
    }

    /// Safe to call at any time. A song without a result is not asked for again until the next launch.
    func fillCovers() {
        guard coverTask == nil else { return }
        coverTask = RequestLimiter.bulk {
            Task(priority: .utility) { [weak self] in
                await self?.findCovers()
                // After a reset, another search may be running.
                if !Task.isCancelled { self?.coverTask = nil }
            }
        }
    }

    /// Asks once more for the songs that had no answer since the launch.
    func retryCovers() {
        coverAttempts = []
        fillCovers()
    }

    private func findCovers() async {
        var pausesLeft = Self.pauses
        while !Task.isCancelled {
            let priority = Array(requestedCovers.prefix(Self.parallel))
            requestedCovers.removeFirst(priority.count)
            if isImporting && importConstrained && priority.isEmpty { return }
            // Publish visible artwork promptly instead of waiting for a full repair batch during an import.
            let limit = priority.isEmpty ? (isImporting ? Self.parallel : Self.batch) : priority.count
            let songs = (try? await db.songsWithoutCover(except: coverAttempts, limit: limit, priority: priority)) ?? []
            if songs.isEmpty {
                if !priority.isEmpty || !requestedCovers.isEmpty { continue }
                return
            }
            let answers = (try? await songs.concurrentMap(limit: isImporting ? 1 : Self.parallel) { song in
                (song.id, await Result { try await CoverFinder.cover(for: song) })
            }) ?? []
            guard !Task.isCancelled else { return }

            var covers: [String: String] = [:]
            var isLimited = false
            var isOffline = false
            for (id, answer) in answers {
                switch answer {
                case .success(let cover):
                    if let cover { covers[id] = cover } else { coverAttempts.insert(id) }
                case .failure(OnlineFailure.rateLimited):
                    isLimited = true
                case .failure(is URLError):
                    isOffline = true
                case .failure:
                    coverAttempts.insert(id)
                }
            }
            if !covers.isEmpty {
                guard (try? await LibraryDatabase.shared.saveCovers(covers)) != nil, !Task.isCancelled else { return }
                await show(covers: covers)
            }
            guard !isOffline else { return }
            if isLimited {
                guard pausesLeft > 0 else { return }
                pausesLeft -= 1
            }
            let wait = isImporting && requestedCovers.isEmpty ? 1200 : 300
            do { try await Task.sleep(for: isLimited ? .seconds(60) : .milliseconds(wait)) } catch { return }
        }
    }

    private func show(covers: [String: String]) async {
        guard covers.keys.contains(where: { data.items[$0]?.playable != nil }) else { return }
        let before = revision
        let updated = await Self.updating(data, covers)
        guard !Task.isCancelled else { return }
        if before == revision { publishCovers(updated) }
        else { await loadStored() }
        if !Task.isCancelled { onCovers?(covers) }
    }

    nonisolated private static func updating(_ snapshot: LibrarySnapshot, _ covers: [String: String]) async -> LibrarySnapshot {
        var data = snapshot
        for (id, address) in covers {
            guard let item = data.items[id], var track = item.playable else { continue }
            track.coverURL = address
            data.items[id] = LibraryItem(id: id, title: item.title, artist: item.artist, album: item.album, playable: track)
        }
        data.tracks = data.tracks.map { track in
            guard let address = covers[track.id] else { return track }
            var track = track
            track.coverURL = address
            return track
        }
        return data
    }
}
