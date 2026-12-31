import Foundation

extension SongLine {
    /// Keep every credit, version marker and punctuation. Avoid collisions even with separators in a name.
    var importKey: String {
        func normalized(_ value: String) -> String {
            value.precomposedStringWithCanonicalMapping.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let name = normalized(artist)
        let song = normalized(title)
        return "\(name.utf8.count):\(name)\(song.utf8.count):\(song):\(duration.rounded())"
    }
}

extension LibraryDatabase {
    /// One indexed lookup per packet. Missing/deleted previews are never treated as usable library songs.
    func importLookup(_ lines: [String: SongLine]) throws -> [String: ImportAnswer] {
        guard !lines.isEmpty else { return [:] }
        let db = try open()
        var hits: [String: ImportAnswer] = [:]
        let input = try ImportKeys.json(lines)
        let playable = """
            t.preview=0 AND (t.source!='local' OR (t.file_path GLOB 'ios:*' AND t.duration_sec>0 AND EXISTS(
              SELECT 1 FROM folder_tracks f JOIN library_folders l ON l.id=f.folder_id
              WHERE f.track_id=t.id AND l.path='ios:Documents')))
            """
        // Old shortcuts accepted other editions up to five seconds away. Only reuse
        // those entries when the duration agrees, just like a grouped artist match.
        // A fresh title search may legitimately return a different catalog duration.
        let durationMatch = """
            ((j.value->>'$.duration')=0 OR
             (t.duration_sec>0 AND abs(t.duration_sec-(j.value->>'$.duration'))<1))
            """
        for row in try db.rows("""
            SELECT j.key,t.id,t.file_path,t.source FROM json_each(?) j
            CROSS JOIN settings s ON s.key IN (?2 || j.key, ?3 || j.key)
            CROSS JOIN tracks t ON t.id=s.value
            WHERE \(playable) AND (s.key=(?3 || j.key) OR \(durationMatch))
            ORDER BY s.key=(?3 || j.key)
            """, [input, ImportKeys.cache, ImportKeys.verified]) {
            if let key = row["key"], let id = liveID(row) { hits[key] = .stored(id) }
        }
        if hits.count == lines.count { return hits }
        let remaining = try ImportKeys.json(lines.filter { hits[$0.key] == nil })
        for row in try db.rows("""
            SELECT j.key,t.id,t.file_path,t.source FROM json_each(?) j
            CROSS JOIN tracks t INDEXED BY track_title ON t.title=(j.value->>'$.title') COLLATE NOCASE
            WHERE t.artist=(j.value->>'$.artist') COLLATE NOCASE AND \(playable)
              AND \(durationMatch)
            ORDER BY abs(t.duration_sec-(j.value->>'$.duration')),t.id
            """, [remaining]) {
            if let key = row["key"], hits[key] == nil, let id = liveID(row) { hits[key] = .stored(id) }
        }
        if hits.count < lines.count {
            for row in try db.rows("""
                SELECT j.key FROM json_each(?) j JOIN settings s ON s.key=? || j.key
                """, [remaining, ImportKeys.negative]) {
                if let key = row["key"], hits[key] == nil { hits[key] = .missing }
            }
        }
        return hits
    }

    private func liveID(_ row: SQLRow) -> String? {
        if row["source"] == "local" {
            guard let url = row["file_path"].flatMap(LocalLibraryScanner.url),
                  FileManager.default.fileExists(atPath: url.path) else { return nil }
        }
        return row["id"]
    }

    /// Only definitive misses are cached, and only until the next import or explicit retry.
    func rememberMisses(_ packet: ImportPacket, _ answers: [ImportAnswer], _ db: SQLite) throws {
        var keys: [String] = []
        for (entry, answer) in zip(packet.entries, answers) {
            if case .missing = answer, let line = entry.line { keys.append(ImportKeys.negative + line.importKey) }
        }
        if !keys.isEmpty {
            try db.rows("INSERT OR IGNORE INTO settings(key,value) SELECT value,1 FROM json_each(?)",
                        [try ImportKeys.json(keys)])
        }
    }
}
