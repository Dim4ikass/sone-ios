import Foundation

/// Remembers which version of every item this device knows. It finds changes of the user by comparing the library with what
/// it was like the last time, so nobody has to report them.
///
/// Its tables lie beside the library, because the cursor and the data must be saved in one transaction. They belong to this
/// device: `BackupExporter` drops them, and no migration knows them.
///
/// - `local`: how the item looks here. Nil while it is not here.
/// - `dirty`: 1 waits for the server, 2 was refused by it and is tried again after the next launch.
/// - `pending`: came from the server and is not in the library yet, see `SyncJournal+Link`.
struct SyncJournal {
    static let schema = """
    CREATE TABLE IF NOT EXISTS sync_state(key TEXT PRIMARY KEY, value TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS sync_files(path TEXT PRIMARY KEY, key TEXT UNIQUE NOT NULL);
    CREATE TABLE IF NOT EXISTS sync_items(
     type TEXT NOT NULL, id TEXT NOT NULL, payload TEXT, local TEXT, updated_at INTEGER NOT NULL, deleted_at INTEGER,
     origin TEXT, dirty INTEGER NOT NULL DEFAULT 0, pending INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(type,id));
    CREATE INDEX IF NOT EXISTS sync_dirty ON sync_items(dirty) WHERE dirty!=0;
    CREATE INDEX IF NOT EXISTS sync_pending ON sync_items(pending) WHERE pending!=0;
    CREATE TEMP TABLE IF NOT EXISTS sync_keys(key TEXT PRIMARY KEY, track INTEGER UNIQUE NOT NULL);
    CREATE TEMP TABLE IF NOT EXISTS sync_now(type TEXT, id TEXT, local TEXT, time INTEGER, PRIMARY KEY(type,id));
    """
    /// For a copy of the library that leaves the device.
    static let removal = """
    DROP TABLE IF EXISTS sync_state; DROP TABLE IF EXISTS sync_files; DROP TABLE IF EXISTS sync_items;
    """
    /// Kinds that lie in the library.
    static let library = "'track','playlist','playlist_track','favorite','history','setting'"
    /// September 2001. The server takes anything below for seconds. An item of unknown age loses against every other.
    static let oldest: Int64 = 1_000_000_000_000

    static var now: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    let db: SQLite
    let device: String

    init(_ db: SQLite, device: String) throws {
        self.db = db
        self.device = device
        try db.script(Self.schema)
    }

    // MARK: - Changes of the user

    /// Notes what has changed here since the last time.
    /// - Returns: Whether something waits for the server.
    func capture(_ local: SyncLocal) throws -> Bool {
        try db.transaction {
            try observe(local)
            try compare(local)
            return try !db.rows("SELECT 1 FROM sync_items WHERE dirty=1 LIMIT 1").isEmpty
        }
    }

    /// Fills `sync_now` with everything that is here.
    func observe(_ local: SyncLocal) throws {
        for row in try db.rows("""
        SELECT file_path FROM tracks WHERE source='local' AND file_path NOT IN(SELECT path FROM sync_files)
        """) {
            guard let path = row["file_path"] else { continue }
            try db.rows("INSERT INTO sync_files(path,key) VALUES(?,?)", [path, "local:" + SyncHash.hex(path)])
        }
        let listening = local.listeningSince.map { String(Int64($0.timeIntervalSince1970)) } ?? "-1"
        try db.script("""
        DELETE FROM temp.sync_keys;
        DELETE FROM temp.sync_now;
        INSERT OR IGNORE INTO temp.sync_keys(key,track)
          SELECT CASE t.source WHEN 'local' THEN f.key ELSE t.source||':'||t.external_id END,t.id
          FROM tracks t LEFT JOIN sync_files f ON t.source='local' AND f.path=t.file_path
          WHERE length(coalesce(t.external_id,''))<=400 AND (t.preview=0
            OR EXISTS(SELECT 1 FROM favorites x WHERE x.track_id=t.id)
            OR EXISTS(SELECT 1 FROM playlist_tracks x WHERE x.track_id=t.id)
            OR EXISTS(SELECT 1 FROM play_history x WHERE x.track_id=t.id));
        INSERT INTO temp.sync_now SELECT 'track',k.key,json_object('source',t.source,'external_id',t.external_id,
          'source_url',t.source_url,'title',t.title,'artist',t.artist,'album',t.album,
          'duration_sec',json(printf('%.3f',t.duration_sec)),'format',t.format,'year',t.year,
          'cover_url',CASE WHEN t.cover_url LIKE 'http%' AND length(t.cover_url)<=2048 THEN t.cover_url END,
          'generic_cover',t.generic_cover,'resolved_url',t.resolved_url,'added_at',t.added_at*1000,'file_path',t.file_path),
          t.added_at*1000 FROM temp.sync_keys k JOIN tracks t ON t.id=k.track;
        INSERT INTO temp.sync_now SELECT 'playlist',p.id,json_object('title',p.title,'source_url',p.source_url,
          'folder',json(CASE WHEN f.id IS NOT NULL THEN json_object('id',f.id,'title',f.title) END),
          'legacy',p.legacy,'exclude_from_mixes',p.exclude_from_mixes),NULL
          FROM playlists p LEFT JOIN folders f ON f.id=p.folder_id;
        INSERT INTO temp.sync_now SELECT 'playlist_track',p.playlist_id||'/'||k.key,json_object('playlist_id',p.playlist_id,
          'track',k.key,'position',p.position,'added_at',p.added_at),p.added_at
          FROM playlist_tracks p JOIN temp.sync_keys k ON k.track=p.track_id;
        INSERT INTO temp.sync_now SELECT 'favorite',k.key,json_object('added_at',f.added_at),f.added_at
          FROM favorites f JOIN temp.sync_keys k ON k.track=f.track_id;
        INSERT INTO temp.sync_now SELECT 'history',h.started_at||':'||k.key,json_object('track',k.key,
          'started_at',h.started_at,'listened_sec',json(printf('%.3f',max(h.listened_sec))),
          'source_playlist_id',max(h.source_playlist_id)),h.started_at*1000
          FROM play_history h JOIN temp.sync_keys k ON k.track=h.track_id WHERE h.started_at!=\(listening)
          GROUP BY h.started_at,k.key;
        INSERT INTO temp.sync_now SELECT 'setting',key,json_object('value',CAST(value AS TEXT)),NULL FROM settings
          WHERE key IN(\(Self.settings)) OR key GLOB '\(LibraryDatabase.notePrefix)*';
        """)
        for (type, records) in local.stores {
            for (index, record) in records.enumerated() {
                // Radio stations know no time. The first one is the newest.
                try insert(type, record, time: Int64(-index))
            }
        }
        if let resume = local.resume, let value = resume.syncValue(keys: try keys(of: resume)) {
            let time = Int64(resume.savedAt.timeIntervalSince1970 * 1000)
            try insert(.playbackResume, SyncLocal.Record(id: "current", value: value), time: min(time, Self.now))
        }
    }

    static let settings = """
    'eq_enabled','eq_preset','eq_preamp_db','eq_bands_json','normalization_enabled','crossfade_secs','gapless_enabled'
    """

    private func insert(_ type: SyncEntity, _ record: SyncLocal.Record, time: Int64) throws {
        try db.rows("INSERT OR IGNORE INTO temp.sync_now VALUES(?,?,?,CAST(? AS INTEGER))", [
            type.rawValue, record.id, record.value.text, String(time)
        ])
    }

    private func keys(of resume: SyncLocal.Resume) throws -> [String: String] {
        let ids = (resume.queue?.list.map(\.id) ?? []) + [resume.place.trackID].compactMap { $0 }
        let rows = try db.rows("""
        SELECT track,key FROM temp.sync_keys WHERE track IN(SELECT CAST(value AS INTEGER) FROM json_each(?))
        """, [SyncValue.array(ids.map(SyncValue.string)).text])
        return Dictionary(rows.map { ($0["track"] ?? "", $0["key"] ?? "") }) { first, _ in first }
    }

    /// Whatever differs from `local` was changed by the user, unless it only caught up with the server.
    func compare(_ local: SyncLocal) throws {
        let now = Self.now
        let changed = min(now, local.changedAt.map { Int64($0.timeIntervalSince1970 * 1000) } ?? now)
        // The first upload must not win against newer changes of other devices.
        let isFirst = try state("captured") == nil
        let seen = ([Self.library] + local.stores.keys.map { "'\($0.rawValue)'" }).joined(separator: ",")
        try db.rows("""
        UPDATE sync_items SET local=n.local,pending=0 FROM temp.sync_now n
        WHERE n.type=sync_items.type AND n.id=sync_items.id AND dirty=0 AND deleted_at IS NULL
          AND sync_items.local IS NOT n.local AND json_patch(payload,n.local)=payload
        """)
        try db.rows("""
        INSERT INTO sync_items(type,id,payload,local,updated_at,origin,dirty)
        SELECT n.type,n.id,json_patch(coalesce(s.payload,'{}'),n.local),n.local,
          CASE WHEN s.id IS NULL AND \(isFirst ? 1 : 0) THEN max(\(Self.oldest),min(coalesce(n.time,0),\(now)))
          ELSE max(CASE n.type WHEN 'playback_resume' THEN n.time ELSE \(changed) END,coalesce(s.updated_at+1,0)) END,?,1
        FROM temp.sync_now n LEFT JOIN sync_items s ON s.type=n.type AND s.id=n.id
        WHERE (s.id IS NULL OR s.local IS NOT n.local)
          AND NOT(n.type='playback_resume' AND s.id IS NOT NULL AND n.time<=s.updated_at)
        ON CONFLICT(type,id) DO UPDATE SET payload=excluded.payload,local=excluded.local,updated_at=excluded.updated_at,
          deleted_at=NULL,origin=excluded.origin,dirty=1,pending=0
        """, [device])
        try db.script("""
        UPDATE sync_items SET payload=json_set(payload,'$.added_at',updated_at+n.time) FROM temp.sync_now n
        WHERE sync_items.type='radio_station' AND dirty=1 AND n.type=sync_items.type AND n.id=sync_items.id
          AND json_extract(payload,'$.added_at') IS NULL;
        """)
        // A file that was only announced by another device may come and go here. The history only grows.
        try db.rows("""
        UPDATE sync_items SET updated_at=max(\(changed),updated_at+1),deleted_at=max(\(changed),updated_at+1),payload=NULL,
          origin=?1,dirty=1,pending=0
        WHERE local IS NOT NULL AND deleted_at IS NULL AND type IN(\(seen)) AND type!='history'
          AND NOT(type='track' AND id GLOB 'local:*' AND origin IS NOT ?1) AND \(Self.isGone)
        """, [device])
        try db.script("""
        UPDATE sync_items SET local=NULL WHERE local IS NOT NULL AND type IN(\(seen)) AND type!='history' AND \(Self.isGone);
        """)
        // The order of a playlist only makes sense as a whole.
        try db.script("""
        UPDATE sync_items SET payload=json_set(payload,'$.position',json_extract(local,'$.position')),dirty=1,
          updated_at=max(\(changed),updated_at+1),origin='\(device)'
        WHERE type='playlist_track' AND dirty=0 AND deleted_at IS NULL AND local IS NOT NULL
          AND substr(id,1,instr(id,'/')) IN(SELECT substr(id,1,instr(id,'/')) FROM sync_items
            WHERE dirty!=0 AND type='playlist_track' AND deleted_at IS NULL)
          AND json_extract(payload,'$.position') IS NOT json_extract(local,'$.position');
        """)
        try setState("captured", "1")
    }

    static let isGone = """
    NOT EXISTS(SELECT 1 FROM temp.sync_now n WHERE n.type=sync_items.type AND n.id=sync_items.id)
    """

    // MARK: - Server

    var cursor: Int64 { get throws { try state("since").flatMap { Int64($0) } ?? 0 } }

    /// Keeps what is newer than the version here, together with the cursor.
    func receive(_ items: [SyncItem], next: Int64? = nil) throws {
        try db.transaction {
            for item in items { try take(item) }
            guard let next else { return }
            // The server was set up anew and wants everything again.
            if try next < cursor { try db.script("UPDATE sync_items SET dirty=1") }
            try setState("since", String(next))
        }
    }

    private func take(_ item: SyncItem) throws {
        // Later versions may know more kinds.
        guard let type = SyncEntity(rawValue: item.type), !item.id.isEmpty else { return }
        let isDeleted = item.deletedAt != nil
        guard isDeleted || item.payload?.isObject == true else { return }
        let payload = isDeleted ? nil : item.payload
        if let row = try db.rows("SELECT payload,updated_at,deleted_at FROM sync_items WHERE type=? AND id=?", [item.type, item.id]).first,
           let known = Int64(row["updated_at"] ?? "") {
            guard item.updatedAt >= known else { return }
            if item.updatedAt == known, (row["deleted_at"] != nil) == isDeleted, row["payload"].flatMap(SyncValue.init(text:)) == payload {
                try db.rows("UPDATE sync_items SET dirty=0 WHERE type=? AND id=? AND dirty!=0", [item.type, item.id])
                return
            }
        }
        let isPending = ![.pinnedItem, .radioStation, .playbackResume].contains(type)
        try db.rows("""
        INSERT INTO sync_items(type,id,payload,updated_at,deleted_at,origin,pending) VALUES(?,?,?,?,?,?,?)
        ON CONFLICT(type,id) DO UPDATE SET payload=excluded.payload,updated_at=excluded.updated_at,
          deleted_at=excluded.deleted_at,origin=excluded.origin,pending=excluded.pending,dirty=0
        """, [item.type, item.id, payload?.text, String(item.updatedAt), item.deletedAt.map { String($0) }, item.origin,
              isPending ? "1" : "0"])
    }

    /// What waits for the server. The equalizer comes first, so that its values are never divided.
    func outgoing(limit: Int) throws -> [SyncItem] {
        try db.rows("""
        SELECT type,id,payload,updated_at,deleted_at FROM sync_items WHERE dirty=1
        ORDER BY type='setting' DESC,id GLOB 'eq_*' DESC,type,id LIMIT \(limit)
        """).compactMap { row in
            guard let type = row["type"], let id = row["id"], let time = Int64(row["updated_at"] ?? "") else { return nil }
            return SyncItem(type: type, id: id, payload: row["payload"].flatMap(SyncValue.init(text:)), updatedAt: time,
                            deletedAt: row["deleted_at"].flatMap { Int64($0) })
        }
    }

    /// Ends the wait of items, unless they have changed again in the meantime.
    func finish(accepted: [SyncItem], rejected: [SyncItem], conflicts: [SyncItem]) throws {
        try db.transaction {
            for (items, state) in [(accepted, "0"), (rejected, "2")] {
                for item in items {
                    try db.rows("UPDATE sync_items SET dirty=CAST(? AS INTEGER) WHERE type=? AND id=? AND updated_at=?", [
                        state, item.type, item.id, String(item.updatedAt)
                    ])
                }
            }
            for item in conflicts { try take(item) }
        }
    }

    /// A clock that was wrong, or a new version of the server: what was refused gets another chance.
    func retryRejected() throws { try db.script("UPDATE sync_items SET dirty=1 WHERE dirty=2") }

    /// Forgets the profile. The library stays.
    func clear() throws {
        try db.script("DELETE FROM sync_state; DELETE FROM sync_items; DELETE FROM sync_files;")
    }

    private func state(_ key: String) throws -> String? {
        try db.rows("SELECT value FROM sync_state WHERE key=?", [key]).first?["value"]
    }

    private func setState(_ key: String, _ value: String) throws {
        try db.rows("INSERT OR REPLACE INTO sync_state(key,value) VALUES(?,?)", [key, value])
    }
}
