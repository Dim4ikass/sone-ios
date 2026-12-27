import Foundation

/// Playlists and songs from elsewhere. The library stays usable while the network answers. Songs are saved in portions, so
/// whatever ends an import early leaves everything that was found until then.
extension LibraryStore {
    /// - Parameter link: A playlist, an album or a song on YouTube, SoundCloud, Spotify, Deezer or VK.
    func importPlaylist(link: String) async -> PlaylistImportResult? {
        var isLong = false
        // The songs of VK are looked for one by one.
        if case .vk = PlaylistLink(link) { isLong = true }
        let report = await importing(isAnnounced: isLong) { id in
            switch try await PlaylistImporter.load(link) {
            case .playlist(let playlist): return .playlist(try await self.save(playlist, of: id))
            case .names(let lines, let key, let title): return try await self.find(lines, key: key, title: title, of: id)
            }
        }
        guard case .playlist(let result) = report else { return nil }
        return result
    }

    /// - Parameter csv: A file from Exportify. The one with the liked songs goes to the favorites, not to a playlist.
    func importList(csv: URL) async -> ImportReport? {
        await importing { id in
            let playlist = try await Task.detached(priority: .userInitiated) { try PlaylistImporter.load(csv: csv) }.value
            guard LikedSongs.isName(csv.lastPathComponent) else { return .playlist(try await self.save(playlist, of: id)) }
            let total = playlist.tracks.count
            let added = try await self.write(id) { try await self.like(playlist.tracks, in: $0, of: id) }
            let isComplete = self.importProgress?.done == total
            return .favorites(added: added, total: total, stop: isComplete ? nil : .cancelled)
        }
    }

    /// - Parameter zip: All playlists of an account from Exportify. The liked songs go to the favorites.
    func importProfile(zip: URL) async -> ImportReport? {
        await importing { id in
            let profile = try await Task.detached(priority: .userInitiated) { try PlaylistImporter.load(zip: zip) }.value
            return try await self.transfer(.spotify(profile), id: id)
        }
    }

    func importSelection(_ selection: MusicTransfer) async -> ImportReport? {
        await importing { id in try await self.transfer(selection, id: id) }
    }

    private func transfer(_ selection: MusicTransfer, id: UUID) async throws -> ImportReport {
        let total = selection.lists.reduce(0) { $0 + $1.count }
        guard total > 0 else { throw PlaylistImportFailure.empty }
        show(ImportProgress(total: total), of: id)
        var result = ProfileImportResult(name: selection.name, skipped: selection.skipped)
        if selection.lists.allSatisfy({ $0.names.isEmpty }) {
            // Exportify already contains catalog IDs. Refresh the library snapshot only once.
            try await write(id) { db in
                for list in selection.lists {
                    guard self.isRunning(id) else { break }
                    if let key = list.key {
                        let item = ImportedPlaylist(key: key, title: list.title, tracks: list.tracks)
                        let before = self.importProgress?.done ?? 0
                        if try await self.save(item, in: db, of: id) != nil {
                            result.playlists += 1
                            result.songs += (self.importProgress?.done ?? before) - before
                        }
                    } else {
                        result.favorites += try await self.like(list.tracks, in: db, of: id)
                    }
                }
            }
        } else {
            let cache = TransferMatches()
            for list in selection.lists {
                guard isRunning(id) else { result.stop = .cancelled; break }
                // Keep one progress bar across lists, without holding the library lock during searches.
                let base = importProgress ?? ImportProgress(total: total)
                var saved = false
                var time: Int64?
                do {
                    result.stop = try await BulkImport.run(list.names, find: { try await cache.find($0) }) { step in
                        self.show(ImportProgress(done: base.done + step.done, total: total, found: base.found + step.found), of: id)
                    } save: { tracks in
                        try await self.write(id) { db in
                            if let key = list.key {
                                let item = ImportedPlaylist(key: key, title: list.title, tracks: tracks)
                                _ = try await db.save(item)
                                if !saved { result.playlists += 1 }
                                result.songs += tracks.count
                            } else {
                                if time == nil { time = try await db.timeOfLikes(count: list.count) }
                                if let stamp = time {
                                    result.favorites += try await db.addFavorites(tracks, at: stamp)
                                    time = stamp - Int64(tracks.count)
                                }
                            }
                            saved = true
                        }
                    }
                } catch PlaylistImportFailure.empty {
                    result.skipped += 1
                } catch OnlineFailure.rateLimited {
                    result.stop = .rateLimited
                } catch where BulkImport.isOffline(error) {
                    result.stop = .offline
                } catch is CancellationError {
                    result.stop = .cancelled
                }
                if result.stop != nil { break }
            }
        }
        if !isRunning(id), importProgress?.done != total { result.stop = .cancelled }
        return .profile(result)
    }

    /// - Parameter text: One song per line, or the content of an M3U file.
    func importSongs(_ text: String, to target: ImportTarget) async -> ImportReport? {
        await importing { id in
            let lines = await Task.detached(priority: .userInitiated) { VKAndTextImporter.songs(in: text) }.value
            guard !lines.isEmpty else { throw PlaylistImportFailure.noNames }
            guard case .playlist(let name) = target else { return try await self.findFavorites(lines, of: id) }
            return try await self.find(lines, key: "text:" + name.lowercased(), title: name, of: id)
        }
    }

    /// Ends the running import. What it has saved stays.
    func cancelImport() { importTask?.cancel() }

    // MARK: - Songs that are only known by name

    private func find(_ lines: [SongLine], key: String, title: String, of id: UUID) async throws -> ImportReport {
        var result: PlaylistImportResult?
        let stop = try await search(lines, of: id) { db, tracks in
            let part = try await db.save(ImportedPlaylist(key: key, title: title, tracks: tracks))
            result = part.adding(to: result)
        }
        guard var result else { throw PlaylistImportFailure.empty }
        result.total = lines.count
        result.stop = stop
        return .playlist(result)
    }

    private func findFavorites(_ lines: [SongLine], of id: UUID) async throws -> ImportReport {
        var time = try await db.timeOfLikes(count: lines.count)
        var added = 0
        let stop = try await search(lines, of: id) { db, tracks in
            added += try await db.addFavorites(tracks, at: time)
            time -= Int64(tracks.count)
        }
        return .favorites(added: added, total: lines.count, stop: stop)
    }

    private func search(
        _ lines: [SongLine], of id: UUID, save: @escaping @MainActor (LibraryDatabase, [OnlineTrack]) async throws -> Void
    ) async throws -> ImportStop? {
        try await BulkImport.run(Array(lines.prefix(VKAndTextImporter.limit)), find: SongMatcher.find) { progress in
            self.show(progress, of: id)
        } save: { tracks in
            try await self.write(id) { try await save($0, tracks) }
        }
    }

    // MARK: - Songs that need no search

    private func save(_ playlist: ImportedPlaylist, of id: UUID) async throws -> PlaylistImportResult {
        show(ImportProgress(total: playlist.tracks.count), of: id)
        guard let result = try await write(id, { try await self.save(playlist, in: $0, of: id) }) else { throw CancellationError() }
        return result
    }

    /// Nil when the import was cancelled before the first song.
    private func save(_ playlist: ImportedPlaylist, in db: LibraryDatabase, of id: UUID) async throws -> PlaylistImportResult? {
        var result: PlaylistImportResult?
        var isComplete = true
        for start in stride(from: 0, to: playlist.tracks.count, by: BulkImport.portion) {
            guard isRunning(id) else {
                isComplete = false
                break
            }
            var part = playlist
            part.tracks = Array(playlist.tracks.dropFirst(start).prefix(BulkImport.portion))
            result = try await db.save(part).adding(to: result)
            advance(by: part.tracks.count, of: id)
        }
        result?.total = playlist.tracks.count
        if !isComplete { result?.stop = .cancelled }
        return result
    }

    private func like(_ songs: [OnlineTrack], in db: LibraryDatabase, of id: UUID) async throws -> Int {
        if importProgress == nil { show(ImportProgress(total: songs.count), of: id) }
        let time = try await db.timeOfLikes(count: songs.count)
        var added = 0
        for start in stride(from: 0, to: songs.count, by: BulkImport.portion) where isRunning(id) {
            let part = Array(songs.dropFirst(start).prefix(BulkImport.portion))
            added += try await db.addFavorites(part, at: time - Int64(start))
            advance(by: part.count, of: id)
        }
        return added
    }

    // MARK: - Steps

    /// One import at a time, the display stays on for it. Returns nil when nothing was saved, `playlistError` then says why.
    /// - Parameter isAnnounced: The user may be somewhere else when it ends.
    private func importing(
        isAnnounced: Bool = true, _ work: @escaping @MainActor (UUID) async throws -> ImportReport
    ) async -> ImportReport? {
        guard !isImporting else { return nil }
        let id = UUID()
        importID = id
        importProgress = nil
        importedPlaylist = nil
        playlistError = nil
        ScreenAwake.shared.set(true, for: id.uuidString)
        // A task of its own, so that `cancelImport` can reach it from any screen.
        let task = RequestLimiter.bulk { Task { try await work(id) } }
        importTask = task
        let result = await task.result
        ScreenAwake.shared.set(false, for: id.uuidString)
        // After a reset the songs belong to a library that is gone.
        guard importID == id else { return nil }
        importID = nil
        importProgress = nil
        importTask = nil
        switch result {
        case .success(let report):
            if case .playlist(let playlist) = report { importedPlaylist = playlist }
            if let stop = report.stop, stop != .cancelled { DiagnosticLog.shared.add(.warning, .imports, "stopped early: \(stop)") }
            fillCovers()
            if isAnnounced { onImport?(report) }
            return report
        case .failure(let error):
            let message = task.isCancelled ? .importCancelled : Self.message(for: error)
            playlistError = message
            if !task.isCancelled { DiagnosticLog.shared.add(.error, .imports, DiagnosticLog.describe(error)) }
            if isAnnounced, !task.isCancelled { onImportFailure?(message) }
            return nil
        }
    }

    /// One change of the library, unless the import has lost it to a reset.
    private func write<T>(_ id: UUID, _ work: @escaping @MainActor (LibraryDatabase) async throws -> T) async throws -> T {
        var result: T?
        let isSaved = await change { db in
            guard self.importID == id else { return }
            result = try await work(db)
        }
        guard isSaved else {
            problem = nil
            throw LibraryFailure.invalid
        }
        guard let result else { throw CancellationError() }
        return result
    }

    private func isRunning(_ id: UUID) -> Bool { importID == id && !Task.isCancelled }

    private func show(_ progress: ImportProgress, of id: UUID) {
        if importID == id { importProgress = progress }
    }

    private func advance(by count: Int, of id: UUID) {
        guard importID == id else { return }
        importProgress?.done += count
        importProgress?.found += count
    }

    private static func message(for error: Error) -> L10nKey {
        switch error {
        case PlaylistImportFailure.link: return .playlistLinkUnsupported
        case PlaylistImportFailure.file: return .playlistFileInvalid
        case PlaylistImportFailure.empty: return .playlistEmpty
        case PlaylistImportFailure.noSongs: return .fileWithoutTracks
        case PlaylistImportFailure.blocked: return .playlistBlocked
        case PlaylistImportFailure.noNames: return .songListEmpty
        case OnlineFailure.rateLimited: return .playlistRateLimited
        case is URLError: return .errorOffline
        case is LibraryFailure: return .libraryFailure
        default: return .playlistImportFailed
        }
    }
}
