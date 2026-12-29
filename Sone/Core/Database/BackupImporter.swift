import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// Declared in project.yml, for this app and for the Files app.
    static let soneBackup = UTType(importedAs: "com.dim4ikass.sone.backup", conformingTo: .data)
}

struct ImportSummary {
    let playlists, favorites, subscriptions, history, eqKeys: Int
}

enum BackupImporter {
    static let fileExtension = "sonebackup"
    /// `.data` and `.item` keep a backup selectable even when a file provider reports no known type.
    /// What the file really is, `load` finds out.
    static let contentTypes: [UTType] = [.soneBackup, .data, .item]

    static func isBackup(_ url: URL) -> Bool { url.pathExtension.lowercased() == fileExtension }

    static func load(_ source: URL) async throws -> ImportSummary {
        guard isBackup(source) else { throw LibraryFailure.invalid }
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: folder) }
        let copy = folder.appendingPathComponent("source.db")
        let staged = folder.appendingPathComponent("stage.db")
        var coordinationError: NSError?
        var failure: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: .withoutChanges, error: &coordinationError) { url in
            do {
                let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                guard info.isRegularFile == true, info.isSymbolicLink != true else { throw LibraryFailure.invalid }
                try manager.copyItem(at: url, to: copy)
            } catch { failure = error }
        }
        if let error = coordinationError { throw error }
        if let error = failure { throw error }
        try validate(copy, staged)
        try Task.checkCancellation()
        return try await LibraryDatabase.shared.merge(staged)
    }

    private static func validate(_ url: URL, _ staged: URL) throws {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard try file.read(upToCount: 16) == Data("SQLite format 3\0".utf8) else { throw LibraryFailure.invalid }
        let source = try SQLite(url.path, readOnly: true)
        guard try source.version() >= 1 else { throw LibraryFailure.invalid }
        try source.check()
        let expected = try SQLite(":memory:")
        try expected.migrate()
        let code = "SELECT name FROM sqlite_master WHERE type IN ('trigger','view')"
        let allowed = Set(try expected.rows(code).compactMap { $0["name"] })
        func checkCode(_ db: SQLite) throws {
            guard try db.rows(code).allSatisfy({ allowed.contains($0["name"] ?? "") }) else {
                throw LibraryFailure.invalid
            }
        }
        try checkCode(source)
        try source.rows("VACUUM INTO ?", [staged.path])
        let copy = try SQLite(staged.path)
        try copy.migrate()
        func columns(_ db: SQLite) throws -> Set<[String]> {
            let sql = """
            SELECT m.name AS tbl,p.name AS col FROM sqlite_master m JOIN pragma_table_info(m.name) p
            WHERE m.type='table' AND m.name NOT LIKE 'sqlite_%'
            """
            return Set(try db.rows(sql).map { [$0["tbl"] ?? "", $0["col"] ?? ""] })
        }
        guard try columns(expected).isSubset(of: columns(copy)) else { throw LibraryFailure.invalid }
        try checkCode(copy)
        try copy.check()
        try copy.script("PRAGMA wal_checkpoint(TRUNCATE); PRAGMA journal_mode=DELETE")
    }
}

extension LibraryDatabase {
    /// Files of this app keep their path in a backup from this app, everything else lies on a computer.
    private static func localPath(_ column: String) -> String {
        "CASE WHEN \(column) GLOB 'ios:*' THEN \(column) ELSE 'pc:'||\(column) END"
    }

    func merge(_ url: URL) throws -> ImportSummary {
        let db = try open()
        try db.rows("ATTACH DATABASE ? AS incoming", [url.path])
        defer { try? db.script("DETACH DATABASE incoming") }
        return try db.transaction {
            // Only copy data into our own schema. Windows paths are opaque metadata, never file URLs. Loudness gains stay
            // behind, they may belong to another level, see `LoudnessMeter`.
            try db.script("""
            CREATE TEMP TABLE track_map(old INTEGER PRIMARY KEY, local_id INTEGER NOT NULL UNIQUE);
            CREATE TEMP TABLE list_map(old TEXT PRIMARY KEY NOT NULL, local_id TEXT NOT NULL UNIQUE);
            INSERT INTO main.tracks(source,file_path,title,artist,album,year,duration_sec,format,sample_rate,
              bit_depth,added_at,modified,external_id,source_url,cover_url,resolved_url,preview,generic_cover)
            SELECT source,CASE WHEN source='local' THEN \(Self.localPath("file_path")) END,title,artist,album,year,duration_sec,
              format,sample_rate,bit_depth,added_at,modified,external_id,source_url,cover_url,resolved_url,preview,
              generic_cover FROM incoming.tracks WHERE true
            ON CONFLICT DO UPDATE SET title=excluded.title,artist=excluded.artist,album=excluded.album,
              source_url=excluded.source_url,resolved_url=excluded.resolved_url,
              cover_url=CASE WHEN tracks.cover_url IS NOT NULL AND NOT tracks.generic_cover
              AND (excluded.cover_url IS NULL OR excluded.generic_cover)
              THEN tracks.cover_url ELSE excluded.cover_url END,
              generic_cover=CASE WHEN tracks.cover_url IS NOT NULL AND NOT tracks.generic_cover
              AND (excluded.cover_url IS NULL OR excluded.generic_cover)
              THEN 0 ELSE excluded.generic_cover END,
              duration_sec=excluded.duration_sec,preview=min(tracks.preview,excluded.preview);
            INSERT INTO track_map SELECT t.id,CASE WHEN t.source='local'
              THEN (SELECT id FROM main.tracks WHERE file_path=\(Self.localPath("t.file_path")))
              ELSE (SELECT id FROM main.tracks WHERE source=t.source AND external_id=t.external_id) END
              FROM incoming.tracks t;
            INSERT INTO main.folders(id,title) SELECT id,title FROM incoming.folders WHERE true
              ON CONFLICT(id) DO UPDATE SET title=excluded.title;
            INSERT INTO list_map SELECT p.id,coalesce(l.id,p.id) FROM incoming.playlists p
              LEFT JOIN main.playlists l ON l.source_url=p.source_url;
            INSERT OR IGNORE INTO main.library_folders(path)
              SELECT 'pc:'||path FROM incoming.library_folders WHERE path NOT GLOB 'ios:*';
            CREATE TEMP TABLE folder_map AS SELECT x.id AS old,l.id AS local_id FROM incoming.library_folders x
              JOIN main.library_folders l ON l.path='pc:'||x.path;
            INSERT OR IGNORE INTO main.folder_tracks(folder_id,track_id) SELECT l.local_id,t.local_id
              FROM incoming.folder_tracks f JOIN folder_map l ON l.old=f.folder_id JOIN track_map t ON t.old=f.track_id;
            INSERT INTO main.playlists(id,title,folder_id,source_url,legacy,exclude_from_mixes,custom_cover_path)
              SELECT m.local_id,p.title,p.folder_id,p.source_url,p.legacy,p.exclude_from_mixes,p.custom_cover_path
              FROM incoming.playlists p JOIN list_map m ON m.old=p.id WHERE true
              ON CONFLICT(id) DO UPDATE SET title=excluded.title,folder_id=excluded.folder_id,
              source_url=excluded.source_url,legacy=excluded.legacy,exclude_from_mixes=excluded.exclude_from_mixes,
              custom_cover_path=CASE WHEN playlists.custom_cover_path GLOB 'ios:*' THEN playlists.custom_cover_path
              ELSE excluded.custom_cover_path END;
            DELETE FROM main.playlist_tracks WHERE playlist_id IN (SELECT local_id FROM list_map);
            INSERT INTO main.playlist_tracks(playlist_id,track_id,position,added_at)
              SELECT p.local_id,t.local_id,x.position,x.added_at FROM incoming.playlist_tracks x
              JOIN list_map p ON p.old=x.playlist_id JOIN track_map t ON t.old=x.track_id ORDER BY x.position;
            INSERT INTO main.favorites(track_id,added_at)
              SELECT t.local_id,f.added_at FROM incoming.favorites f JOIN track_map t ON f.track_id=t.old WHERE true
              ON CONFLICT(track_id) DO UPDATE SET added_at=excluded.added_at;
            INSERT OR IGNORE INTO main.saved(kind,id)
              SELECT s.kind,coalesce(p.local_id,'local-'||f.local_id,s.id) FROM incoming.saved s
              LEFT JOIN list_map p ON s.kind='collection' AND p.old=s.id
              LEFT JOIN folder_map f ON s.kind='collection' AND s.id='local-'||f.old ORDER BY s.rowid;
            INSERT OR REPLACE INTO main.disliked_recommendations(entity_type,key,title,artist,source_id,created_at)
              SELECT entity_type,key,title,artist,source_id,created_at FROM incoming.disliked_recommendations;
            INSERT OR REPLACE INTO main.artist_subscriptions(artist_key,name,deezer_id,cover_url,subscribed_at)
              SELECT artist_key,name,deezer_id,cover_url,subscribed_at FROM incoming.artist_subscriptions;
            INSERT INTO main.play_history(track_id,started_at,listened_sec,source_playlist_id)
              SELECT t.local_id,h.started_at,h.listened_sec,p.local_id FROM incoming.play_history h
              LEFT JOIN track_map t ON t.old=h.track_id LEFT JOIN list_map p ON p.old=h.source_playlist_id
              WHERE NOT EXISTS (SELECT 1 FROM main.play_history x WHERE x.started_at=h.started_at
                AND x.track_id IS t.local_id AND x.source_playlist_id IS p.local_id AND x.listened_sec=h.listened_sec);
            CREATE TEMP TABLE import_counts AS SELECT changes() AS history;
            INSERT OR REPLACE INTO main.settings(key,value) SELECT key,value FROM incoming.settings
              WHERE key IN ('eq_enabled','eq_preset','eq_preamp_db','eq_bands_json');
            INSERT OR REPLACE INTO main.settings(key,value)
              SELECT key,CASE lower(trim(value,' "'))
                WHEN 'neumorphism' THEN 'aura'
                WHEN 'liquidglass' THEN 'liquidGlass'
                WHEN 'liquid-glass' THEN 'liquidGlass'
                WHEN 'liquid_glass' THEN 'liquidGlass'
                ELSE lower(trim(value,' "')) END
              FROM incoming.settings
              WHERE key IN ('design','ui_design','design_style','theme_design')
                AND lower(trim(value,' "')) IN ('neumorphism','liquidglass','liquid-glass','liquid_glass','aura','swiss','scrapbook');
            INSERT OR REPLACE INTO main.settings(key,value) SELECT '\(Self.notePrefix)'||m.local_id,s.value
              FROM incoming.settings s JOIN list_map m ON s.key='\(Self.notePrefix)'||m.old;
            """)
            try Self.transferAlbumLikes(db, importing: true)
            // Reject incomplete mappings even if the input omitted SQLite constraints.
            guard try db.rows("""
            SELECT 1 WHERE (SELECT count(*) FROM incoming.playlist_tracks) !=
              (SELECT count(*) FROM main.playlist_tracks WHERE playlist_id IN (SELECT local_id FROM list_map))
              OR EXISTS(SELECT 1 FROM incoming.favorites f LEFT JOIN track_map t ON t.old=f.track_id WHERE t.old IS NULL)
              OR EXISTS(SELECT 1 FROM incoming.play_history h LEFT JOIN track_map t ON t.old=h.track_id
                LEFT JOIN list_map p ON p.old=h.source_playlist_id WHERE
                (h.track_id IS NOT NULL AND t.old IS NULL) OR (h.source_playlist_id IS NOT NULL AND p.old IS NULL))
            """).isEmpty else { throw LibraryFailure.invalid }
            _ = try Self.readEQ(db)
            let counts = try db.rows("""
            SELECT (SELECT count(*) FROM list_map) AS lists,(SELECT count(*) FROM incoming.favorites) AS likes,
              (SELECT count(*) FROM incoming.artist_subscriptions) AS artists, history,
              (SELECT count(*) FROM incoming.settings WHERE key IN
                ('eq_enabled','eq_preset','eq_preamp_db','eq_bands_json')) AS eq FROM import_counts
            """).first ?? [:]
            try db.script("DROP TABLE temp.import_counts; DROP TABLE temp.track_map; DROP TABLE temp.list_map; DROP TABLE temp.folder_map")
            _ = try snapshot()
            guard try db.rows("PRAGMA main.foreign_key_check").isEmpty else { throw LibraryFailure.invalid }
            func count(_ key: String) -> Int { Int(counts[key] ?? "") ?? 0 }
            return ImportSummary(playlists: count("lists"), favorites: count("likes"), subscriptions: count("artists"),
                                 history: count("history"), eqKeys: count("eq"))
        }
    }
}
