import Foundation

/// Looks for missing covers in the background, a few songs at a time.
extension LibraryStore {
    private static let batch = 12
    private static let parallel = 3
    private static let pauses = 3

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
            let songs = (try? await LibraryDatabase.shared.songsWithoutCover(except: coverAttempts, limit: Self.batch)) ?? []
            guard !songs.isEmpty else { return }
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
                show(covers: covers)
            }
            guard !isOffline else { return }
            if isLimited {
                guard pausesLeft > 0 else { return }
                pausesLeft -= 1
            }
            do { try await Task.sleep(for: isLimited ? .seconds(60) : .milliseconds(300)) } catch { return }
        }
    }

    private func show(covers: [String: String]) {
        var data = data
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
        self.data = data
        onCovers?(covers)
    }
}
