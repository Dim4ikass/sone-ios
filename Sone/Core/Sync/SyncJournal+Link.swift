import Foundation

/// Brings what came from the server into the library, after the last page: an entry may arrive before its song.
extension SyncJournal {
    /// - Returns: The kinds that look different now. What refers to an unknown song or playlist goes on waiting.
    func link(_ local: SyncLocal) throws -> Set<SyncEntity> {
        // Only the library is compared, the other stores are not known at this moment.
        var local = local
        local.stores = [:]
        local.resume = nil
        return try db.transaction {
            guard try !db.rows("SELECT 1 FROM sync_items WHERE pending=1 LIMIT 1").isEmpty else { return [] }
            // Otherwise a change of the last seconds would pass for one of the server.
            try observe(local)
            try compare(local)
            // The scan forgets a file of another device that nobody refers to. Now somebody may do so.
            try db.script("""
            UPDATE sync_items SET pending=1 WHERE type='track' AND local IS NULL AND deleted_at IS NULL AND id IN(
              SELECT CASE type WHEN 'favorite' THEN id ELSE substr(id,instr(id,CASE type WHEN 'history' THEN ':' ELSE '/' END)+1) END
              FROM sync_items WHERE pending=1 AND deleted_at IS NULL AND type IN('favorite','playlist_track','history'));
            """)
            try linkTracks()
            let moves = try linkPlaylists()
            try observe(local)
            try linkEntries()
            try linkHistory()
            try linkSettings()
            try unlinkTracks()

            try observe(local)
            // What is deleted elsewhere and could not go away here looks new the next time, and comes back everywhere.
            try db.rows("""
            UPDATE sync_items SET local=CASE WHEN deleted_at IS NULL THEN n.local END FROM temp.sync_now n
            WHERE n.type=sync_items.type AND n.id=sync_items.id
              AND sync_items.local IS NOT CASE WHEN deleted_at IS NULL THEN n.local END
            """)
            try db.script("""
            UPDATE sync_items SET local=NULL
            WHERE local IS NOT NULL AND type IN(\(Self.library)) AND type!='history' AND \(Self.isGone);
            """)
            let done = try db.rows("""
            UPDATE sync_items SET pending=0 WHERE pending=1
              AND (type NOT IN('playlist_track','favorite','history') OR deleted_at IS NOT NULL OR NOT \(Self.isGone))
            RETURNING type
            """)
            if !moves.isEmpty {
                for move in moves { try merge(move) }
                // The merged playlists are a change of this device.
                local.changedAt = nil
                try observe(local)
                try compare(local)
            }
            return Set(done.compactMap { $0["type"].flatMap(SyncEntity.init(rawValue:)) })
        }
    }

    // MARK: - Songs

    private static let isHere = """
    EXISTS(SELECT 1 FROM folder_tracks x JOIN library_folders l ON l.id=x.folder_id
      WHERE l.path='ios:Documents' AND x.track_id=tracks.id)
    """

    private func linkTracks() throws {
        for row in try db.rows("""
        SELECT id,json_extract(payload,'$.file_path') AS path FROM sync_items
        WHERE type='track' AND pending=1 AND deleted_at IS NULL AND id GLOB 'local:*'
        """) {
            guard let id = row["id"], let path = row["path"], "local:" + SyncHash.hex(path) == id else { continue }
            try db.rows("INSERT OR IGNORE INTO sync_files(path,key) VALUES(?,?)", [path, id])
        }
        // A file that is here knows its own tags best.
        try db.rows("""
        INSERT INTO tracks(source,external_id,source_url,file_path,title,artist,album,duration_sec,format,year,cover_url,
          generic_cover,resolved_url,added_at)
        SELECT p->>'source',CASE WHEN p->>'source'!='local' THEN p->>'external_id' END,
          CASE WHEN p->>'source'!='local' THEN p->>'source_url' END,CASE p->>'source' WHEN 'local' THEN p->>'file_path' END,
          p->>'title',coalesce(p->>'artist',''),coalesce(p->>'album',''),
          max(0,CAST(coalesce(p->>'duration_sec',0) AS REAL)),coalesce(p->>'format',''),p->>'year',
          CASE WHEN p->>'cover_url' LIKE 'https://%' THEN p->>'cover_url' END,coalesce(p->>'generic_cover',0)=1,
          CASE WHEN p->>'resolved_url' LIKE 'https://%' THEN p->>'resolved_url' END,
          coalesce(CAST(p->>'added_at' AS INTEGER)/1000,unixepoch())
        FROM (SELECT id,payload AS p FROM sync_items WHERE type='track' AND pending=1 AND deleted_at IS NULL)
        WHERE typeof(p->>'title')='text' AND ((p->>'source' IN('youtube','soundcloud','spotify','deezer')
            AND id=(p->>'source')||':'||(p->>'external_id') AND p->>'source_url' LIKE 'https://%')
          OR (p->>'source'='local' AND EXISTS(SELECT 1 FROM sync_files f WHERE f.key=id AND f.path=p->>'file_path')))
        ON CONFLICT DO UPDATE SET title=excluded.title,artist=excluded.artist,album=excluded.album,
          source_url=excluded.source_url,added_at=excluded.added_at,preview=0,
          duration_sec=CASE WHEN excluded.duration_sec>0 THEN excluded.duration_sec ELSE duration_sec END,
          format=CASE excluded.format WHEN '' THEN format ELSE excluded.format END,year=coalesce(excluded.year,year),
          generic_cover=CASE WHEN excluded.cover_url IS NULL THEN generic_cover ELSE excluded.generic_cover END,
          cover_url=coalesce(excluded.cover_url,cover_url),resolved_url=coalesce(excluded.resolved_url,resolved_url)
        WHERE NOT \(Self.isHere)
        """)
    }

    /// Songs that nothing refers to any more become search hits again, and those go away with the time.
    private func unlinkTracks() throws {
        try db.script("""
        UPDATE tracks SET preview=1 WHERE preview=0 AND cached_path IS NULL AND NOT \(Self.isHere)
          AND id IN(SELECT k.track FROM sync_items s JOIN temp.sync_keys k ON k.key=s.id
            WHERE s.type='track' AND s.pending=1 AND s.deleted_at IS NOT NULL);
        """)
    }

    // MARK: - Playlists

    /// Two devices have imported the same playlist. The smaller ID stays.
    struct Move { let from, to: String }

    private func linkPlaylists() throws -> [Move] {
        for table in ["saved WHERE kind='collection' AND", "playlists WHERE"] {
            try db.script("""
            DELETE FROM \(table) id IN(SELECT id FROM sync_items WHERE type='playlist' AND pending=1 AND deleted_at IS NOT NULL);
            """)
        }
        var moves: [Move] = []
        for row in try db.rows("""
        SELECT id,json_extract(payload,'$.source_url') AS url,json_extract(payload,'$.folder.id') AS folder,
          json_extract(payload,'$.folder.title') AS name FROM sync_items
        WHERE type='playlist' AND pending=1 AND deleted_at IS NULL AND length(id)<=64 AND id NOT GLOB '*[^0-9A-Za-z_-]*'
          AND json_type(payload,'$.title')='text' ORDER BY updated_at,id
        """) {
            guard let id = row["id"] else { continue }
            if let url = row["url"],
               let other = try db.rows("SELECT id FROM playlists WHERE source_url=? AND id!=?", [url, id]).first?["id"] {
                if other < id {
                    moves.append(Move(from: id, to: other))
                    continue
                }
                moves.append(Move(from: other, to: id))
                try db.rows("UPDATE playlists SET source_url=NULL WHERE id=?", [other])
            }
            let folder = row["name"] == nil ? nil : row["folder"]
            if let folder {
                try db.rows("INSERT INTO folders(id,title) VALUES(?,?) ON CONFLICT(id) DO UPDATE SET title=excluded.title", [
                    folder, row["name"]
                ])
                try db.rows("INSERT OR IGNORE INTO saved(kind,id) VALUES('folder',?)", [folder])
            }
            try db.rows("""
            INSERT INTO playlists(id,title,source_url,folder_id,legacy,exclude_from_mixes)
            SELECT id,payload->>'title',payload->>'source_url',?,coalesce(payload->>'legacy',0)=1,
              coalesce(payload->>'exclude_from_mixes',0)=1 FROM sync_items WHERE type='playlist' AND id=?
            ON CONFLICT(id) DO UPDATE SET title=excluded.title,source_url=excluded.source_url,folder_id=excluded.folder_id,
              legacy=excluded.legacy,exclude_from_mixes=excluded.exclude_from_mixes
            """, [folder, id])
            // The root of the library, see `PlaylistFolders`.
            try db.rows(folder == nil ? "INSERT OR IGNORE INTO saved(kind,id) VALUES('collection',?)"
                : "DELETE FROM saved WHERE kind='collection' AND id=?", [id])
        }
        return moves
    }

    private func linkEntries() throws {
        let entries = """
        (SELECT substr(id,1,instr(id,'/')-1) AS list,substr(id,instr(id,'/')+1) AS song,payload,deleted_at FROM sync_items
          WHERE type='playlist_track' AND pending=1)
        """
        try db.script("""
        DELETE FROM playlist_tracks WHERE (playlist_id,track_id) IN(
          SELECT e.list,k.track FROM \(entries) e JOIN temp.sync_keys k ON k.key=e.song WHERE e.deleted_at IS NOT NULL);
        INSERT INTO playlist_tracks(playlist_id,track_id,position,added_at)
          SELECT p.id,k.track,(SELECT coalesce(max(position),0) FROM playlist_tracks)+row_number() OVER (),
            coalesce(CAST(e.payload->>'added_at' AS INTEGER),0)
          FROM \(entries) e JOIN playlists p ON p.id=e.list JOIN temp.sync_keys k ON k.key=e.song WHERE e.deleted_at IS NULL
          ON CONFLICT(playlist_id,track_id) DO UPDATE SET added_at=excluded.added_at;
        DELETE FROM favorites WHERE track_id IN(SELECT k.track FROM sync_items s JOIN temp.sync_keys k ON k.key=s.id
          WHERE s.type='favorite' AND s.pending=1 AND s.deleted_at IS NOT NULL);
        INSERT INTO favorites(track_id,added_at) SELECT k.track,coalesce(CAST(s.payload->>'added_at' AS INTEGER),s.updated_at)
          FROM sync_items s JOIN temp.sync_keys k ON k.key=s.id
          WHERE s.type='favorite' AND s.pending=1 AND s.deleted_at IS NULL ORDER BY 2
          ON CONFLICT(track_id) DO UPDATE SET added_at=excluded.added_at;
        """)
        for row in try db.rows("""
        SELECT DISTINCT p.id FROM sync_items s JOIN playlists p ON p.id=substr(s.id,1,instr(s.id,'/')-1)
        WHERE s.type='playlist_track' AND s.pending=1 AND s.deleted_at IS NULL
        """) {
            if let id = row["id"] { try arrange(id) }
        }
    }

    /// Two devices may have used the same position. The schema allows it only once, so the later one moves on. Gaps stay:
    /// whatever has its place already does not have to be sent again.
    private func arrange(_ playlist: String) throws {
        try db.rows("UPDATE playlist_tracks SET position=-1-position WHERE playlist_id=?", [playlist])
        try db.rows("""
        UPDATE playlist_tracks SET position=o.place FROM (
          SELECT track,number+max(wish-number) OVER (ORDER BY number) AS place FROM (
            SELECT track,wish,row_number() OVER (ORDER BY wish,added_at,key) AS number FROM (
              SELECT p.track_id AS track,p.added_at,k.key,
                min(max(coalesce(CAST(s.payload->>'position' AS INTEGER),-1-p.position),0),1000000000) AS wish
              FROM playlist_tracks p LEFT JOIN temp.sync_keys k ON k.track=p.track_id
              LEFT JOIN sync_items s ON s.type='playlist_track' AND s.id=p.playlist_id||'/'||k.key AND s.deleted_at IS NULL
              WHERE p.playlist_id=?1))) o
        WHERE playlist_id=?1 AND track_id=o.track
        """, [playlist])
    }

    /// Moves everything into the playlist that stays.
    private func merge(_ move: Move) throws {
        // Songs of a playlist that has never been in the library are only in the journal.
        try db.rows("""
        INSERT INTO playlist_tracks(playlist_id,track_id,position,added_at)
        SELECT ?1,track,(SELECT coalesce(max(position),-1) FROM playlist_tracks WHERE playlist_id=?1)
          +row_number() OVER (ORDER BY position,track),added_at FROM (
            SELECT track_id AS track,position,added_at FROM playlist_tracks WHERE playlist_id=?2
            UNION SELECT k.track,s.payload->>'position',s.payload->>'added_at' FROM sync_items s
              JOIN temp.sync_keys k ON k.key=substr(s.id,length(?2)+2)
              WHERE s.type='playlist_track' AND s.deleted_at IS NULL AND s.id GLOB ?2||'/*')
        WHERE EXISTS(SELECT 1 FROM playlists WHERE id=?1) ON CONFLICT DO NOTHING
        """, [move.to, move.from])
        try db.rows("UPDATE play_history SET source_playlist_id=? WHERE source_playlist_id=?", [move.to, move.from])
        try db.rows("""
        UPDATE playlists SET custom_cover_path=coalesce(custom_cover_path,
          (SELECT custom_cover_path FROM playlists WHERE id=?2)) WHERE id=?1
        """, [move.to, move.from])
        try db.rows("UPDATE OR IGNORE settings SET key='\(LibraryDatabase.notePrefix)'||? WHERE key='\(LibraryDatabase.notePrefix)'||?", [
            move.to, move.from
        ])
        try db.rows("DELETE FROM saved WHERE kind='collection' AND id=?", [move.from])
        try db.rows("DELETE FROM playlists WHERE id=?", [move.from])
        let now = Self.now
        try db.rows("""
        UPDATE sync_items SET updated_at=max(\(now),updated_at+1),deleted_at=max(\(now),updated_at+1),payload=NULL,local=NULL,
          origin=?2,dirty=1,pending=0
        WHERE deleted_at IS NULL AND ((type='playlist' AND id=?1) OR (type='playlist_track' AND id GLOB ?1||'/*'))
        """, [move.from, device])
    }

    // MARK: - History and settings

    private func linkHistory() throws {
        let sessions = """
        (SELECT k.track,CAST(substr(s.id,1,instr(s.id,':')-1) AS INTEGER) AS started,s.deleted_at,
            CAST(s.payload->>'listened_sec' AS REAL) AS seconds,
            (SELECT id FROM playlists WHERE id=s.payload->>'source_playlist_id') AS list
          FROM sync_items s JOIN temp.sync_keys k ON k.key=substr(s.id,instr(s.id,':')+1)
          WHERE s.type='history' AND s.pending=1)
        """
        try db.script("""
        DELETE FROM play_history WHERE (track_id,started_at) IN(SELECT track,started FROM \(sessions) WHERE deleted_at IS NOT NULL);
        UPDATE play_history SET listened_sec=x.seconds,source_playlist_id=x.list FROM \(sessions) x
          WHERE track_id=x.track AND started_at=x.started AND x.deleted_at IS NULL AND x.seconds>0;
        INSERT INTO play_history(track_id,started_at,listened_sec,source_playlist_id)
          SELECT x.track,x.started,x.seconds,x.list FROM \(sessions) x WHERE x.deleted_at IS NULL AND x.seconds>0 AND x.started>0
          AND NOT EXISTS(SELECT 1 FROM play_history h WHERE h.track_id=x.track AND h.started_at=x.started);
        """)
    }

    private static let designKeys: Set<String> = ["design", "ui_design", "design_style", "theme_design"]

    private func linkSettings() throws {
        let designList = Self.designKeys.map { "'\($0)'" }.joined(separator: ",")
        for row in try db.rows("""
        SELECT s.id,s.payload->>'value' AS value,s.deleted_at,o.value AS old FROM sync_items s LEFT JOIN settings o ON o.key=s.id
        WHERE s.type='setting' AND s.pending=1 AND (s.id IN(\(Self.settings),\(designList)) OR s.id GLOB '\(LibraryDatabase.notePrefix)*')
        """) {
            guard let key = row["id"] else { continue }
            guard let raw = row["value"], row["deleted_at"] == nil else {
                if key.hasPrefix(LibraryDatabase.notePrefix) { try db.rows("DELETE FROM settings WHERE key=?", [key]) }
                continue
            }
            let value: String
            if Self.designKeys.contains(key) {
                guard let style = AppDesignStyle(stored: raw) else { continue }
                value = style.rawValue
            } else {
                let isFlag = ["normalization_enabled", "gapless_enabled"].contains(key)
                guard !isFlag || ["0", "1"].contains(raw), key != "crossfade_secs" || Double(raw)?.isFinite == true else { continue }
                value = raw
            }
            let save = "INSERT OR REPLACE INTO settings(key,value) VALUES(?,?)"
            try db.rows(save, [key, value])
            if key.hasPrefix("eq_"), (try? LibraryDatabase.readEQ(db)) == nil, let old = row["old"] { try db.rows(save, [key, old]) }
        }
    }
}
