import Combine
import Foundation

/// Imported tracks. The folder itself is the storage for now, step 2 can put a database behind the
/// same interface.
@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var tracks: [Track] = []
    @Published private(set) var isBusy = false
    /// Names of the files that the last import could not read.
    @Published private(set) var failedImports: [String] = []

    func reload() async {
        isBusy = true
        tracks = await Task.detached(priority: .userInitiated) {
            var tracks: [Track] = []
            for url in AudioImporter.importedFiles() {
                if let track = try? await AudioImporter.readTrack(at: url) {
                    tracks.append(track)
                }
            }
            return tracks
        }.value
        isBusy = false
    }

    /// Copies the files into the sandbox and returns the new tracks.
    func importFiles(_ urls: [URL]) async -> [Track] {
        isBusy = true
        let result = await Task.detached(priority: .userInitiated) {
            await Self.copyAndRead(urls)
        }.value

        let newIDs = Set(result.imported.map(\.id))
        tracks = result.imported + tracks.filter { !newIDs.contains($0.id) }
        failedImports = result.failed
        isBusy = false
        return result.imported
    }

    func delete(_ track: Track) {
        guard case .file(let url) = track.source else { return }
        try? FileManager.default.removeItem(at: url)
        tracks.removeAll { $0.id == track.id }
    }

    func tracks(matching query: String) -> [Track] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        return tracks.filter { track in
            track.title.localizedStandardContains(query)
                || (track.artist?.localizedStandardContains(query) ?? false)
        }
    }

    nonisolated private static func copyAndRead(_ urls: [URL]) async -> (imported: [Track], failed: [String]) {
        var imported: [Track] = []
        var failed: [String] = []
        for url in urls {
            do {
                let copy = try AudioImporter.copyIntoSandbox(url)
                do {
                    imported.append(try await AudioImporter.readTrack(at: copy))
                } catch {
                    // The picked file itself is returned if it already was in the folder. Keep that one.
                    if copy != url { try? FileManager.default.removeItem(at: copy) }
                    throw error
                }
            } catch {
                failed.append(url.lastPathComponent)
            }
        }
        return (imported, failed)
    }
}
