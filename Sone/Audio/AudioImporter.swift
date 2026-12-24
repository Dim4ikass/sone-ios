import AVFoundation
import UIKit
import UniformTypeIdentifiers

/// Copies audio files into the sandbox and reads their tags. Everything here runs off the main thread.
enum AudioImporter {
    /// Visible in the Files app under "On My iPhone > Sone".
    static let directory = URL.documentsDirectory.appending(path: "ImportedAudio", directoryHint: .isDirectory)

    static let contentTypes: [UTType] = {
        let flac = UTType(filenameExtension: "flac", conformingTo: .audio)
        return [.audio, .mp3, .mpeg4Audio, .wav] + [flac].compactMap { $0 }
    }()

    private static let artworkSide: CGFloat = 900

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
                try fileManager.copyItem(at: readableURL, to: destination)
            } catch {
                copyError = error
            }
        }
        if let error = coordinationError { throw error }
        if let error = copyError { throw error }
        return destination
    }

    /// Imported files, newest first.
    static func importedFiles() -> [URL] {
        let keys: Set<URLResourceKey> = [.addedToDirectoryDateKey, .creationDateKey, .isRegularFileKey]
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: Array(keys),
            options: .skipsHiddenFiles
        )) ?? []

        let dated: [(url: URL, date: Date)] = files.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else {
                return nil
            }
            return (url, values.addedToDirectoryDate ?? values.creationDate ?? .distantPast)
        }
        return dated.sorted { $0.date > $1.date }.map { $0.url }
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

    // MARK: - Tags

    /// Throws if the engine cannot open the file, so the library never lists unplayable entries.
    static func readTrack(at url: URL) async throws -> Track {
        let file = try AVAudioFile(forReading: url)
        let duration = Double(file.length) / file.processingFormat.sampleRate
        guard duration > 0 else { throw PlaybackError.unreadableSource }

        let asset = AVURLAsset(url: url)
        let metadata = (try? await asset.load(.commonMetadata)) ?? []
        let title = await text(.commonIdentifierTitle, in: metadata)
        let artist = await text(.commonIdentifierArtist, in: metadata)
        let fallback = namesFromFile(url)

        return Track(
            id: url.lastPathComponent,
            source: .file(url),
            title: title ?? fallback.title,
            artist: artist ?? fallback.artist,
            duration: duration,
            artwork: await artwork(in: metadata)
        )
    }

    private static func text(_ identifier: AVMetadataIdentifier, in metadata: [AVMetadataItem]) async -> String? {
        let items = AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: identifier)
        guard let item = items.first, let value = try? await item.load(.stringValue) else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func artwork(in metadata: [AVMetadataItem]) async -> UIImage? {
        let items = AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: .commonIdentifierArtwork)
        guard
            let item = items.first,
            let data = try? await item.load(.dataValue),
            let image = UIImage(data: data)
        else { return nil }
        return image.downscaled(toLongSide: artworkSide)
    }

    /// Untagged files are often named "Artist - Title".
    private static func namesFromFile(_ url: URL) -> (title: String, artist: String?) {
        let name = url.deletingPathExtension().lastPathComponent
        let parts = name.components(separatedBy: " - ")
        guard parts.count >= 2, !parts[0].isEmpty else { return (name, nil) }
        return (parts.dropFirst().joined(separator: " - "), parts[0])
    }
}
