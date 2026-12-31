import Foundation

extension LibraryDatabase {
    /// Called only from the same transaction that replaces the pending packet and the cursor.
    func writeImport(
        _ matches: [(ImportEntry, ImportAnswer)], _ packet: ImportPacket, done: Bool, job: inout ImportJob, _ db: SQLite
    ) throws {
        let targetKey = ImportKeys.target + packet.list.uuidString
        var target = try ImportKeys.read(ImportDestination.self, targetKey, db) ?? ImportDestination()
        if let key = packet.key, let id = target.playlistID {
            // A user deletion while a request was in flight is intentional. Never resurrect that playlist.
            target.deleted = try db.rows("SELECT 1 FROM playlists WHERE id=? AND source_url=?", [id, key]).isEmpty
        }
        if !matches.isEmpty, !target.deleted {
            let ids = try importedIDs(matches, &job, db)
            let json = try ImportKeys.json(ids)
            if let key = packet.key {
                guard let row = try db.rows("""
                    INSERT INTO playlists(id,title,source_url) VALUES(lower(hex(randomblob(16))),?,?)
                    ON CONFLICT(source_url) DO UPDATE SET source_url=excluded.source_url RETURNING id,title
                    """, [packet.title, key]).first, let id = row["id"] else { throw LibraryFailure.invalid }
                target.playlistID = id
                if target.position == nil {
                    try db.rows("""
                        INSERT OR IGNORE INTO saved(kind,id)
                        SELECT 'collection',id FROM playlists WHERE id=? AND folder_id IS NULL
                        """, [id])
                    guard let next = try db.rows("""
                        SELECT coalesce(max(position)+1,0) AS slot,
                          max(CAST(unixepoch('subsec')*1000 AS INTEGER),coalesce(max(added_at)+1,0)) AS stamp
                        FROM playlist_tracks WHERE playlist_id=?
                        """, [id]).first else { throw LibraryFailure.invalid }
                    target.position = next["slot"].flatMap(Int64.init)
                    target.time = next["stamp"].flatMap(Int64.init)
                }
                guard let base = target.position, let time = target.time else { throw LibraryFailure.invalid }
                let added = try insertMembers(ids, json, id, base, time, db)
                if job.kind == .playlist {
                    job.playlistID = id
                    job.playlistTitle = row["title"]
                }
                if target.countedBy != job.id { job.playlists += 1 }
                job.added += added
                job.songs += matches.count
            } else {
                if target.time == nil { target.time = try timeOfLikes(count: packet.count) }
                guard let time = target.time else { throw LibraryFailure.invalid }
                let new = try db.rows("""
                    INSERT INTO favorites(track_id,added_at)
                    SELECT value->>'$.id',CAST(? AS INTEGER)-(value->>'$.slot') FROM json_each(?) WHERE 1
                    ON CONFLICT(track_id) DO NOTHING RETURNING track_id
                    """, [String(time), json])
                job.favorites += new.count
            }
            target.countedBy = job.id
        }
        if done, packet.last, target.countedBy != job.id || target.deleted { job.skipped += 1 }
        try ImportKeys.store(target, targetKey, db)
    }

    private struct Member: Codable {
        let slot: Int
        let id: String
    }

    /// The common path inserts a whole portion at once. If the user compacted the list meanwhile,
    /// make room only at occupied slots and keep the relative order of all of the user's songs.
    private func insertMembers(
        _ members: [Member], _ json: String, _ id: String, _ base: Int64, _ time: Int64, _ db: SQLite
    ) throws -> Int {
        let occupied = try db.rows("""
            SELECT 1 FROM json_each(?) j CROSS JOIN playlist_tracks p
              ON p.playlist_id=? AND p.position=CAST(? AS INTEGER)+(j.value->>'$.slot')
            WHERE p.track_id != (j.value->>'$.id') LIMIT 1
            """, [json, id, String(base)])
        if occupied.isEmpty {
            return try db.rows("""
                INSERT INTO playlist_tracks(playlist_id,track_id,position,added_at)
                SELECT ?,value->>'$.id',CAST(? AS INTEGER)+(value->>'$.slot'),CAST(? AS INTEGER)+(value->>'$.slot')
                FROM json_each(?) WHERE 1 ON CONFLICT(playlist_id,track_id) DO NOTHING RETURNING track_id
                """, [id, String(base), String(time), json]).count
        }
        var added = 0
        for member in members {
            guard try db.rows("SELECT 1 FROM playlist_tracks WHERE playlist_id=? AND track_id=?", [id, member.id]).isEmpty else {
                continue
            }
            let slot = String(base + Int64(member.slot))
            if try !db.rows("SELECT 1 FROM playlist_tracks WHERE playlist_id=? AND position=?", [id, slot]).isEmpty {
                try db.rows("UPDATE playlist_tracks SET position=-position-1 WHERE playlist_id=? AND position>=?", [id, slot])
                try db.rows("UPDATE playlist_tracks SET position=-position WHERE playlist_id=? AND position<0", [id])
            }
            try db.rows("INSERT INTO playlist_tracks(playlist_id,track_id,position,added_at) VALUES(?,?,?,?)",
                        [id, member.id, slot, String(time + Int64(member.slot))])
            added += 1
        }
        return added
    }

    /// RETURNING order is unspecified. Rejoin by the stable catalog identity before assigning positions.
    private func importedIDs(
        _ matches: [(ImportEntry, ImportAnswer)], _ job: inout ImportJob, _ db: SQLite
    ) throws -> [Member] {
        let songs = matches.compactMap { (_, answer) -> OnlineTrack? in
            if case .online(let track) = answer { return track }
            return nil
        }
        var catalog: [String] = []
        if !songs.isEmpty {
            let json = try ImportKeys.json(songs)
            let known = """
                SELECT t.id FROM json_each(?) j CROSS JOIN tracks t
                ON t.source=(j.value->>'$.site') AND t.external_id=(j.value->>'$.id')
                """
            job.progress.existing += try db.rows(known + " WHERE t.preview=0", [json]).count
            try db.rows("""
                INSERT INTO tracks(source,external_id,source_url,title,artist,album,duration_sec,cover_url,format,preview,generic_cover)
                SELECT value->>'$.site',value->>'$.id',value->>'$.page',value->>'$.title',value->>'$.artist',
                 value->>'$.album',value->>'$.duration',nullif(trim(value->>'$.cover'),''),'',0,value->>'$.hasGenericCover'
                FROM json_each(?) WHERE 1
                ON CONFLICT(source,external_id) DO UPDATE SET preview=0,source_url=excluded.source_url,
                 cover_url=CASE WHEN generic_cover AND NOT excluded.generic_cover AND excluded.cover_url IS NOT NULL
                  THEN excluded.cover_url ELSE coalesce(nullif(trim(cover_url),''),excluded.cover_url) END,
                 generic_cover=CASE WHEN excluded.cover_url IS NOT NULL AND (generic_cover OR nullif(trim(cover_url),'') IS NULL)
                  THEN excluded.generic_cover ELSE generic_cover END,
                 duration_sec=CASE WHEN duration_sec=0 THEN excluded.duration_sec ELSE duration_sec END
                """, [json])
            catalog = try db.rows(known + " ORDER BY j.key", [json]).compactMap { $0["id"] }
            guard catalog.count == songs.count else { throw LibraryFailure.invalid }
        }
        var next = catalog.makeIterator()
        var cache: [String: String] = [:]
        var members: [Member] = []
        for (entry, answer) in matches {
            let id: String
            if case .stored(let existing) = answer {
                id = existing
                job.progress.existing += 1
                job.cacheHits += 1
            } else if let new = next.next() {
                id = new
            } else { throw LibraryFailure.invalid }
            if let line = entry.line { cache[ImportKeys.verified + line.importKey] = id }
            members.append(Member(slot: entry.index, id: id))
        }
        if !cache.isEmpty {
            try db.rows("INSERT OR REPLACE INTO settings(key,value) SELECT key,value FROM json_each(?)",
                        [try ImportKeys.json(cache)])
        }
        return members
    }
}
