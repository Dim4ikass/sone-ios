import Foundation
import UniformTypeIdentifiers

/// Copies audio files into the sandbox for the library scanner. Everything here runs off the main thread.
enum AudioImporter {
    /// Visible in the Files app under "On My iPhone > Sone".
    static let directory = URL.documentsDirectory.appending(path: "ImportedAudio", directoryHint: .isDirectory)

    static let contentTypes: [UTType] = {
        let flac = UTType(filenameExtension: "flac", conformingTo: .audio)
        return [.audio, .mp3, .mpeg4Audio, .wav] + [flac].compactMap { $0 }
    }()

    // MARK: - Files

    /// Copies a picked file into `ImportedAudio` and returns the copy.
    static func copyIntoSandbox(_ url: URL) throws -> URL {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let folder = url.deletingLastPathComponent().resolvingSymlinksInPath().path
        if folder == directory.resolvingSymlinksInPath().path { return url }

        let destination = freeDestination(for: url)
        var coordinationError: NSError?
        var copyError: Error?
        // The coordinator downloads the file first if it still lives in iCloud.
        NSFileCoordinator().coordinate(
            readingItemAt: url,
            options: .withoutChanges,
            error: &coordinationError
        ) { readableURL in
            do {
                let values = try readableURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                guard values.isRegularFile == true, values.isSymbolicLink != true else { throw PlaybackError.unreadableSource }
                try fileManager.copyItem(at: readableURL, to: destination)
            } catch {
                copyError = error
            }
        }
        if let error = coordinationError { throw error }
        if let error = copyError { throw error }
        return destination
    }

    /// "Song.mp3", then "Song 2.mp3" and so on.
    private static func freeDestination(for url: URL) -> URL {
        let name = url.deletingPathExtension().lastPathComponent
        let pathExtension = url.pathExtension
        var candidate = directory.appending(path: url.lastPathComponent, directoryHint: .notDirectory)
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            let numbered = pathExtension.isEmpty ? "\(name) \(number)" : "\(name) \(number).\(pathExtension)"
            candidate = directory.appending(path: numbered, directoryHint: .notDirectory)
            number += 1
        }
        return candidate
    }
}
