import Combine
import Foundation

@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var data = LibrarySnapshot()
    @Published private(set) var isBusy = false
    @Published private(set) var failedImports: [String] = []
    @Published private(set) var problem: L10nKey?
    @Published private(set) var summary: ImportSummary?
    @Published private(set) var backupError: L10nKey?
    @Published private(set) var importedPlaylist: PlaylistImportResult?
    @Published private(set) var playlistError: L10nKey?
    /// Changes when a play was written down, for lists that are made from the history.
    @Published private(set) var historyRevision = 0
    /// Receives the number of new songs after every import of files.
    var onFilesImported: ((Int) -> Void)?
    private let db = LibraryDatabase.shared
    var tracks: [Track] { data.tracks }

    func reload() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        problem = nil
        failedImports = []
        do {
            data = try await db.snapshot()
            let (snapshot, skipped) = try await LocalLibraryScanner.scan()
            data = snapshot
            failedImports = skipped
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
            historyRevision += 1
        } catch LibraryFailure.newer { backupError = .backupNewer }
        catch { backupError = .backupFailed }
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
            backupError = .backupExportFailed
            return nil
        }
    }

    // MARK: - Playlists of the user

    /// Returns the ID of the new playlist, or nil when it could not be saved.
    func createPlaylist(_ title: String) async -> String? {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isBusy, !title.isEmpty else { return nil }
        isBusy = true
        defer { isBusy = false }
        do {
            let id = try await db.createPlaylist(title)
            data = try await db.snapshot()
            return id
        } catch {
            problem = .libraryFailure
            return nil
        }
    }

    func add(_ track: Track, toPlaylist id: String) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            try await db.add(track.id, toPlaylist: id)
            data = try await db.snapshot()
        } catch { problem = .libraryFailure }
    }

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

    // MARK: - Playlists from elsewhere

    /// - Parameter link: A playlist, an album or a song on YouTube, SoundCloud, Spotify or Deezer.
    func importPlaylist(link: String) async -> PlaylistImportResult? {
        await importPlaylist { try await PlaylistImporter.load(link) }
    }

    /// - Parameter csv: A file from Exportify.
    func importPlaylist(csv: URL) async -> PlaylistImportResult? {
        await importPlaylist {
            try await Task.detached(priority: .userInitiated) { try PlaylistImporter.load(csv: csv) }.value
        }
    }

    private func importPlaylist(_ load: () async throws -> ImportedPlaylist) async -> PlaylistImportResult? {
        guard !isBusy else { return nil }
        isBusy = true
        defer { isBusy = false }
        importedPlaylist = nil
        playlistError = nil
        do {
            let result = try await db.save(await load())
            data = try await db.snapshot()
            importedPlaylist = result
            return result
        } catch {
            playlistError = Self.message(for: error)
            return nil
        }
    }

    private static func message(for error: Error) -> L10nKey {
        switch error {
        case PlaylistImportFailure.link: return .playlistLinkUnsupported
        case PlaylistImportFailure.file: return .playlistFileInvalid
        case PlaylistImportFailure.empty: return .playlistEmpty
        case OnlineFailure.rateLimited: return .playlistRateLimited
        case is URLError: return .errorOffline
        case is LibraryFailure: return .libraryFailure
        default: return .playlistImportFailed
        }
    }

    func record(_ session: ListeningSession) {
        Task {
            do {
                try await db.record(session)
                historyRevision += 1
                if data.items[session.track.id] == nil { data = try await db.snapshot() }
            } catch { problem = .libraryFailure }
        }
    }
}
