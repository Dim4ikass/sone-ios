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
    private let db = LibraryDatabase.shared
    private var playing: (id: String, date: Date, instant: TimeInterval, playlist: String?)?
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
            return copied.compactMap { file in
                if let track = byPath[file.url.path] { return track }
                if file.created && skipped.contains(file.url.lastPathComponent) { try? FileManager.default.removeItem(at: file.url) }
                failedImports.append(file.url.lastPathComponent)
                return nil
            }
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
        } catch LibraryFailure.newer { backupError = .backupNewer }
        catch { backupError = .backupFailed }
    }

    /// The audio engine publishes transitions even for remote controls and interruptions.
    func playbackChanged(_ state: PlaybackState, track: Track?) {
        let now = ProcessInfo.processInfo.systemUptime
        if let prior = playing {
            playing = nil
            Task {
                do { try await db.record(prior.id, started: prior.date, seconds: now - prior.instant, playlist: prior.playlist) }
                catch { problem = .libraryFailure }
            }
        }
        if state == .playing, let track = track, case .file = track.source {
            playing = (track.id, Date(), now, track.playlistID)
        }
    }

    func tracks(matching query: String) -> [Track] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        return tracks.filter { track in
            track.title.localizedStandardContains(query)
                || (track.artist?.localizedStandardContains(query) ?? false)
        }
    }
}
