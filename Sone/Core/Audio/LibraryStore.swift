import Combine
import Foundation

/// The library as the screens show it. The parts are in `LibraryStore+….swift` and share the members below, so
/// these cannot be private. The screens only read them.
@MainActor
final class LibraryStore: ObservableObject {
    @Published var data = LibrarySnapshot() {
        didSet {
            revision += 1
            arts = [:]
        }
    }
    /// Grows with every change of `data`. Whoever keeps something that is made from it compares this number.
    private(set) var revision = 0
    /// See `art(of:)`.
    var arts: [String: CoverArt] = [:]
    @Published var isBusy = false
    @Published private(set) var failedImports: [String] = []
    @Published var problem: L10nKey?
    @Published private(set) var summary: ImportSummary?
    @Published private(set) var backupError: L10nKey?
    @Published var importedPlaylist: PlaylistImportResult?
    @Published var playlistError: L10nKey?
    /// The running import from elsewhere. A new number, or none, makes an old one stop before it saves.
    @Published var importID: UUID?
    /// Nil while the list itself is still loading.
    var importProgress: ImportProgress? {
        get { meter.progress }
        set { meter.progress = newValue }
    }
    /// Counts the songs of an import, for the view that shows them.
    let meter = ImportMeter()
    var importTask: Task<ImportReport, Error>?
    /// For lists that are made from the plays that were written down.
    let history = PlayHistory()
    @Published var smartPlaylists: [SmartPlaylist: [String]] = [:]
    @Published var duplicateQuestion: DuplicateQuestion?
    /// Screens that can show the question. The last one lies on top.
    var duplicateHosts: [UUID] = []
    /// Receives the number of new songs after every import of files.
    var onFilesImported: ((Int) -> Void)?
    /// Receives what a long import has brought.
    var onImport: ((ImportReport) -> Void)?
    /// Receives why such an import has brought nothing.
    var onImportFailure: ((L10nKey) -> Void)?
    /// Receives covers that were found later, by the ID of the song.
    var onCovers: (([String: String]) -> Void)?
    let db = LibraryDatabase.shared
    var coverTask: Task<Void, Never>?
    /// Songs that were asked for since the launch.
    var coverAttempts: Set<String> = []
    var tracks: [Track] { data.tracks }
    var isImporting: Bool { importID != nil }

    /// What is saved, for the first screen and after a sync. The files are compared later.
    func loadStored() async {
        repeat {
            await waitUntilIdle()
            guard let stored = try? await db.snapshot() else { return }
            // A change that began meanwhile shows its own result, but maybe only a part of it.
            if !isBusy { return show(stored) }
        } while !Task.isCancelled
    }

    /// Mostly nothing has changed since the last time, and nothing has to be drawn again.
    private func show(_ snapshot: LibrarySnapshot) {
        if snapshot != data { data = snapshot }
    }

    func reload() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        problem = nil
        failedImports = []
        do {
            if data.items.isEmpty { show(try await db.snapshot()) }
            let (snapshot, skipped) = try await LocalLibraryScanner.scan()
            show(snapshot)
            failedImports = skipped
            fillCovers()
        } catch { problem = .libraryFailure }
    }

    func importFiles(_ urls: [URL]) async -> [Track] {
        guard !isBusy else { return [] }
        isBusy = true
        defer { isBusy = false }
        problem = nil
        failedImports = []
        do {
            let (copied, failed) = await Task.detached(priority: .userInitiated) {
                var files: [(url: URL, created: Bool)] = []
                var failures: [String] = []
                for url in urls {
                    do {
                        guard LocalLibraryScanner.formats.contains(url.pathExtension.lowercased()) else {
                            throw PlaybackError.unreadableSource
                        }
                        let copy = try AudioImporter.copyIntoSandbox(url)
                        files.append((copy.resolvingSymlinksInPath(), copy != url))
                    } catch { failures.append(url.lastPathComponent) }
                }
                return (files, failures)
            }.value
            failedImports = failed
            let (snapshot, skipped) = try await LocalLibraryScanner.scan()
            data = snapshot
            var byPath: [String: Track] = [:]
            for track in tracks {
                if case .file(let url) = track.source { byPath[url.path] = track }
            }
            let imported = copied.compactMap { file -> Track? in
                if let track = byPath[file.url.path] { return track }
                if file.created && skipped.contains(file.url.lastPathComponent) { try? FileManager.default.removeItem(at: file.url) }
                failedImports.append(file.url.lastPathComponent)
                return nil
            }
            if !imported.isEmpty { onFilesImported?(imported.count) }
            return imported
        } catch { problem = .libraryFailure; return [] }
    }

    func delete(_ track: Track) async {
        guard !isBusy, case .file(let url) = track.source else { return }
        do {
            try FileManager.default.removeItem(at: url)
            await reload()
        } catch { problem = .libraryFailure }
    }

    func toggle(_ id: String) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            let favorites = try await db.toggleFavorite(id)
            data.favorites = favorites
            // A like brings a song from the internet into the library.
            if data.items[id] == nil { data = try await db.snapshot() }
        } catch { problem = .libraryFailure }
    }

    func restore(_ result: Result<URL, Error>) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        summary = nil
        backupError = nil
        do {
            let url = try result.get()
            summary = try await BackupImporter.load(url)
            data = try await db.snapshot()
            history.didChange()
            fillCovers()
        } catch LibraryFailure.newer { backupError = .backupNewer }
        catch {
            DiagnosticLog.shared.add(.error, .backup, "import: \(DiagnosticLog.describe(error))")
            backupError = .backupFailed
        }
    }

    /// Nil when there is no backup to hand out, `backupError` then says why.
    func makeBackup() async -> BackupDocument? {
        guard !isBusy else { return nil }
        isBusy = true
        defer { isBusy = false }
        backupError = nil
        do {
            return BackupDocument(file: try await BackupExporter.create())
        } catch {
            DiagnosticLog.shared.add(.error, .backup, "export: \(DiagnosticLog.describe(error))")
            backupError = .backupExportFailed
            return nil
        }
    }

    /// Call after songs were added to the device or deleted from it.
    func reloadDownloads() async {
        guard let ids = try? await db.downloads() else { return }
        if ids.allSatisfy({ data.items[$0] != nil }) {
            if data.downloads != ids { data.downloads = ids }
        } else if let snapshot = try? await db.snapshot() {
            // A download brings a song from the internet into the library.
            data = snapshot
        }
    }

    // MARK: - Changes

    /// Runs one change after the other and shows its result. Returns false when it could not be saved.
    @discardableResult
    func change(_ work: (LibraryDatabase) async throws -> Void) async -> Bool {
        await waitUntilIdle()
        isBusy = true
        defer { isBusy = false }
        problem = nil
        do {
            try await work(db)
            data = try await db.snapshot()
            return true
        } catch {
            problem = .libraryFailure
            return false
        }
    }

    /// An import from the internet takes some seconds.
    private func waitUntilIdle() async {
        while isBusy, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
    }

    /// Everything is gone, except for the files in the folder of the app: they are read again.
    func reset() async {
        // A running import or scan would write into the new library.
        importTask?.cancel()
        importID = nil
        importProgress = nil
        await waitUntilIdle()
        isBusy = true
        coverTask?.cancel()
        coverTask = nil
        coverAttempts = []
        do {
            try await db.reset()
            problem = nil
        } catch { problem = .libraryFailure }
        data = (try? await db.snapshot()) ?? LibrarySnapshot()
        summary = nil
        backupError = nil
        importedPlaylist = nil
        playlistError = nil
        smartPlaylists = [:]
        duplicateQuestion = nil
        history.didChange()
        isBusy = false
        let failure = problem
        await reload()
        if let failure { problem = failure }
    }

    // MARK: - Songs of a list

    /// The songs of a list that can be played.
    /// - Parameter playlistID: Lets the statistics know where the songs were started from.
    func queue(_ ids: [String], playlistID: String? = nil) -> [Track] {
        ids.compactMap { data.items[$0]?.playable }.map { original in
            var track = original
            track.playlistID = playlistID
            return track
        }
    }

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

    // MARK: - History

    func record(_ session: ListeningSession) {
        Task {
            do {
                try await db.record(session)
                history.didChange()
                if data.items[session.track.id] == nil { data = try await db.snapshot() }
            } catch { problem = .libraryFailure }
        }
    }
}
