import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Writes the library as a .sonebackup that the Windows version can open too: one SQLite file with
/// schema 7, without the audio cache and without anything that means something only on this phone.
enum BackupExporter {
    private static let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("SoneExport", isDirectory: true)

    /// Deletes the last export.
    static func clear() { try? FileManager.default.removeItem(at: folder) }

    /// The file lies in a temporary folder until `BackupDocument` hands it to the system.
    static func create(from library: LibraryDatabase = .shared) async throws -> URL {
        let manager = FileManager.default
        clear()
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(name(for: Date()))
        do {
            try await library.copy(to: file)
            try prepare(file)
            return file
        } catch {
            try? manager.removeItem(at: folder)
            throw error
        }
    }

    /// "Sone 2026-12-24.sonebackup"
    static func name(for date: Date) -> String {
        let day = date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        return "Sone \(day).\(BackupImporter.fileExtension)"
    }

    private static func prepare(_ file: URL) throws {
        let copy = try SQLite(file.path)
        try copy.transaction {
            try LibraryDatabase.transferAlbumLikes(copy, importing: false)
            // Imported Windows paths get back their old form. An empty `modified` makes the scanner of either
            // version read the tags and the cover again, because covers do not travel with a backup. Neither do the
            // loudness gains, Windows brings its tracks to another level. The journal of the sync belongs to this device.
            try copy.script("""
            \(SyncJournal.removal)
            UPDATE tracks SET cover_path=NULL,cached_path=NULL,cached_size_bytes=0,last_accessed_at=NULL;
            UPDATE tracks SET modified='' WHERE source='local';
            UPDATE tracks SET loudness_gain_db=NULL;
            DELETE FROM settings WHERE key GLOB 'ios:import:*' OR key GLOB 'ios:mix:*';
            DELETE FROM settings WHERE key='\(LibraryDatabase.loudnessKey)';
            UPDATE tracks SET file_path=substr(file_path,4) WHERE file_path GLOB 'pc:*';
            DELETE FROM library_folders WHERE path='ios:Documents';
            DELETE FROM mix_tracks WHERE kind GLOB 'genre-*' OR kind IN ('flow','forYou','forgotten');
            DELETE FROM mixes WHERE kind GLOB 'genre-*' OR kind IN ('flow','forYou','forgotten');
            UPDATE library_folders SET path=substr(path,4) WHERE path GLOB 'pc:*';
            """)
        }
        // Everything belongs into the one file, there must be no "-wal" next to it.
        try copy.script("PRAGMA journal_mode=DELETE; VACUUM")
        guard try copy.version() == 7 else { throw LibraryFailure.invalid }
        try copy.check()
    }
}

extension LibraryDatabase {
    /// A consistent copy, even while the library is in use.
    fileprivate func copy(to file: URL) throws {
        try open().rows("VACUUM INTO ?", [file.path])
    }
}

/// Hands a finished backup to `fileExporter`.
struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.soneBackup]

    let file: URL

    init(file: URL) {
        self.file = file
    }

    /// Backups are read by `BackupImporter` only.
    init(configuration: ReadConfiguration) throws {
        throw CocoaError(.featureUnsupported)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        try FileWrapper(url: file)
    }
}
