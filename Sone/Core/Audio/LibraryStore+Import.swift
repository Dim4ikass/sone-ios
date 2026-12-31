import Foundation

extension LibraryStore {
    func importPlaylist(link: String) async -> PlaylistImportResult? {
        var announced = false
        if case .vk = PlaylistLink(link) { announced = true }
        let report = await startImport(announced: announced) { id in
            switch try await PlaylistImporter.load(link) {
            case .playlist(let playlist):
                return try await self.enqueue(playlist, id, liked: false)
            case .names(let songs, let key, let title):
                let list = MusicTransfer.List(title: title, key: key, names: songs)
                return try await self.db.enqueueImport(MusicTransfer(name: title, lists: [list]), id: id, kind: .playlist)
            }
        }
        guard case .playlist(let result) = report else { return nil }
        return result
    }

    private func enqueue(_ playlist: ImportedPlaylist, _ id: UUID, liked: Bool) async throws -> ImportJob {
        let list = MusicTransfer.List(title: playlist.title, key: liked ? nil : playlist.key, tracks: playlist.tracks)
        return try await db.enqueueImport(MusicTransfer(name: playlist.title, lists: [list]), id: id,
                                          kind: liked ? .favorites : .playlist, partial: playlist.isPartial)
    }

    func importList(csv: URL) async -> ImportReport? {
        await startImport { id in
            let playlist = try await Task.detached { try PlaylistImporter.load(csv: csv) }.value
            return try await self.enqueue(playlist, id, liked: LikedSongs.isName(csv.lastPathComponent))
        }
    }

    func importProfile(zip: URL) async -> ImportReport? {
        await startImport { id in
            let transfer = try await Task.detached { MusicTransfer.spotify(try PlaylistImporter.load(zip: zip)) }.value
            return try await self.db.enqueueImport(transfer, id: id, kind: .profile)
        }
    }

    func importSelection(_ selection: MusicTransfer) async -> ImportReport? {
        await startImport { try await self.db.enqueueImport(selection, id: $0, kind: .profile) }
    }

    func importSongs(_ text: String, to target: ImportTarget) async -> ImportReport? {
        await startImport { id in
            let lines = await Task.detached { VKAndTextImporter.songs(in: text) }.value
            guard !lines.isEmpty else { throw PlaylistImportFailure.noNames }
            var list = MusicTransfer.List(title: "", key: nil, names: lines)
            if case .playlist(let name) = target { list = MusicTransfer.List(title: name, key: "text:" + name.lowercased(), names: lines) }
            return try await self.db.enqueueImport(MusicTransfer(name: list.title, lists: [list]), id: id,
                                                   kind: list.key == nil ? .favorites : .playlist)
        }
    }

    func retryUnmatched(incompleteOnly: Bool = false) async {
        _ = await startImport { try await self.db.retryImport(id: $0, incompleteOnly: incompleteOnly) }
    }

    func resumeImport() async { await restore(user: true) }
    func restoreImport() async { await restore(user: false) }

    private func restore(user: Bool) async {
        guard importTask == nil else { return }
        do {
            guard var job = try await db.importJob(), importTask == nil,
                  importID == nil || importID == job.id else { return }
            let phase = job.progress.phase
            importProgress = job.progress
            if phase == .completed || phase == .cancelled { importID = nil; return }
            importID = job.id
            if phase == .rateLimited, (job.retryAfter?.timeIntervalSinceNow ?? 0) > 0 {
                scheduleImport(job)
                return
            }
            if !user {
                if phase == .paused || phase == .failed { return }
                if phase == .offline && !NetworkStatus.shared.isOnline { return }
            }
            // The system progress display takes its first snapshot synchronously in onImportStart.
            job.progress.phase = .running
            _ = await startImport(resuming: job, user: user) { id in
                guard let restored = try await self.db.setImportPhase(.running, id: id) else { throw CancellationError() }
                return restored
            }
        } catch { playlistError = .libraryFailure }
    }

    private func scheduleImport(_ job: ImportJob) {
        guard let date = job.retryAfter, [.offline, .rateLimited].contains(job.progress.phase) else { return }
        importWake?.cancel()
        importWake = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(1, min(180, date.timeIntervalSinceNow)))) } catch { return }
            guard let self, self.importID == job.id, self.importTask == nil else { return }
            self.onImportWake?()
        }
    }

    func cancelImport() { requestStop(.cancelled) }
    func pauseImport() { requestStop(.paused) }
    func interruptImport() { requestStop(.interrupted) }

    private func requestStop(_ phase: ImportPhase) {
        guard let id = importID, importRequest != .cancelled else { return }
        if phase == .interrupted && (importTask == nil || importRequest == .paused) { return }
        importWake?.cancel()
        importRequest = phase
        if importTask != nil {
            // Pausing during preparation still has to save the selected metadata first.
            if importProgress?.phase != .preparing || phase == .cancelled {
                // Persist the user's intent without waiting for an in-flight catalog request to unwind.
                let earlier = importStop
                importStop = Task {
                    _ = await earlier?.result
                    return try await db.setImportPhase(phase, id: id)
                }
                importTask?.cancel()
            }
            return
        }
        importTask = Task {
            guard let job = try await db.setImportPhase(phase, id: id) else { throw CancellationError() }
            return job
        }
        Task { _ = await finishImport(id, announced: false, started: false) }
    }

    func resetImport() {
        importWake?.cancel()
        importTask?.cancel()
        importTask = nil
        importStop = nil
        importRequest = nil
        importProgress = nil
        if let id = importID { onImportEnd?(id) }
        importID = nil
    }

    private func startImport(
        resuming: ImportJob? = nil, user: Bool = true, announced: Bool = true,
        prepare: @escaping @MainActor (UUID) async throws -> ImportJob
    ) async -> ImportReport? {
        guard importTask == nil, !isImporting || resuming != nil else { return nil }
        let id = resuming?.id ?? UUID()
        importID = id
        importWake?.cancel()
        importRequest = nil
        importProgress = resuming?.progress ?? ImportProgress(phase: .preparing)
        importedPlaylist = nil
        playlistError = nil
        onImportStart?(id, user)
        importTask = RequestLimiter.bulk {
            Task(priority: .utility) {
                let job = try await prepare(id)
                guard self.importID == id, self.importRequest == nil else { throw CancellationError() }
                // Once the checkpoint exists, even the first catalog lookup can be paused.
                if self.importProgress?.phase == .preparing { self.importProgress = job.progress }
                var nextCoverCheck = Date()
                return try await BulkImport.process(job, in: self.db, artistPage: SongMatcher.artistPage,
                                                    constrained: { self.importConstrained }) { step in
                    if self.importID == id { self.importProgress = step }
                    if self.importID == id, step.found > 0, !self.importConstrained, Date() >= nextCoverCheck {
                        self.fillCovers()
                        nextCoverCheck = Date().addingTimeInterval(30)
                    }
                }
            }
        }
        return await finishImport(id, announced: announced, started: true)
    }

    private func finishImport(_ id: UUID, announced: Bool, started: Bool) async -> ImportReport? {
        guard let task = importTask else { return nil }
        let result = await task.result
        guard importID == id else { return nil }
        var job = try? result.get()
        if let stop = importStop, let saved = try? await stop.value { job = saved }
        guard importID == id else { return nil }
        importStop = nil
        let request = importRequest
        if (request != nil && job?.progress.phase != request) || job == nil {
            let phase = request ?? (task.isCancelled ? .interrupted : .failed)
            do { job = try await db.setImportPhase(phase, id: id) }
            catch {
                guard importID == id else { return nil }
                importTask = nil
                importRequest = nil
                importProgress?.phase = .failed
                playlistError = .libraryFailure
                if started { onImportEnd?(id) }
                onImportFailure?(.libraryFailure)
                return nil
            }
        }
        guard importID == id else { return nil }
        importRequest = nil
        importTask = nil
        if let job {
            importProgress = job.progress
            if [.completed, .cancelled].contains(job.progress.phase) { importID = nil }
            scheduleImport(job)
        } else {
            importID = nil
            importProgress = nil
        }
        if started { onImportEnd?(id) }
        if job != nil { await loadStored() }
        guard importTask == nil else { return nil }
        if importID == nil { fillCovers() }
        if let job, [.completed, .cancelled].contains(job.progress.phase) {
            if let report = job.report {
                if case .playlist(let playlist) = report { importedPlaylist = playlist }
                if announced { onImport?(report) }
                return report
            }
            playlistError = job.progress.phase == .cancelled ? .importCancelled : .playlistEmpty
        } else if case .failure(let error) = result, request == nil {
            playlistError = Self.message(for: error)
        } else if job == nil, request == .cancelled {
            playlistError = .importCancelled
        }
        if announced, request == nil, let playlistError { onImportFailure?(playlistError) }
        return nil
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
