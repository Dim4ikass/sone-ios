import Foundation

extension LibraryDatabase {
    /// Encode off the database actor so that playing a song can still read the library during a large selection.
    nonisolated func enqueueImport(
        _ transfer: MusicTransfer, id: UUID, kind: ImportJob.Kind, partial: Bool = false
    ) async throws -> ImportJob {
        let total = transfer.lists.reduce(0) { $0 + $1.count }
        guard total > 0 else { throw PlaylistImportFailure.empty }
        let count = transfer.lists.filter { $0.count > 0 }.count
        let progress = ImportProgress(total: total, listCount: count)
        var job = ImportJob(id: id, kind: kind, name: transfer.name, progress: progress, skipped: transfer.skipped)
        job.isPartial = partial
        var packets: [String] = []
        var targets: [UUID: String] = [:]
        var number = 0
        for list in transfer.lists where list.count > 0 {
            number += 1
            let identity = UUID()
            targets[identity] = list.key
            for start in stride(from: 0, to: list.count, by: ImportPacket.size) {
                try Task.checkCancellation()
                let end = min(start + ImportPacket.size, list.count)
                let entries = (start..<end).map { index -> ImportEntry in
                    if index < list.tracks.count { return ImportEntry(index: index, track: list.tracks[index]) }
                    return ImportEntry(index: index, line: list.names[index - list.tracks.count])
                }
                let packet = ImportPacket(
                    list: identity, number: number, title: list.title, key: list.key,
                    count: list.count, entries: entries, last: end == list.count
                )
                packets.append(try ImportKeys.json(packet))
            }
        }
        job.packets = packets.count
        return try await install(job, packets, targets)
    }

    private func install(_ input: ImportJob, _ packets: [String], _ targets: [UUID: String]) throws -> ImportJob {
        try Task.checkCancellation()
        let db = try open()
        return try db.transaction {
            try readyForImport(db)
            var job = input
            for (list, key) in targets {
                if let id = try db.rows("SELECT id FROM playlists WHERE source_url=?", [key]).first?["id"] {
                    try ImportKeys.store(ImportDestination(playlistID: id), ImportKeys.target + list.uuidString, db)
                }
            }
            for (index, packet) in packets.enumerated() {
                try Task.checkCancellation()
                try db.rows("INSERT INTO settings(key,value) VALUES(?,?)", [ImportKeys.pending + String(index), packet])
            }
            try updateRetryCounts(&job.progress, db)
            try ImportKeys.store(job, ImportKeys.job, db)
            return job
        }
    }

    /// Keep the originals until their retry transaction has actually succeeded.
    func retryImport(id: UUID, incompleteOnly: Bool = false) throws -> ImportJob {
        let db = try open()
        return try db.transaction {
            try readyForImport(db)
            let rows = try db.rows("""
                SELECT key, json_extract(value,'$.list') AS list,
                    CASE WHEN ?='1' THEN (SELECT count(*) FROM json_each(s.value,'$.entries') e
                        WHERE e.value->>'$.incomplete'=1) ELSE json_array_length(value,'$.entries') END AS count
                FROM settings s WHERE key GLOB ? ORDER BY list,key
                """, [incompleteOnly ? "1" : "0", ImportKeys.missing + "*"]).filter { $0["count"] != "0" }
            let total = rows.reduce(0) { $0 + ($1["count"].flatMap(Int.init) ?? 0) }
            guard total > 0 else { throw PlaylistImportFailure.empty }
            let progress = ImportProgress(total: total, retryCount: total)
            var job = ImportJob(id: id, kind: .profile, name: "", progress: progress, retrying: true)
            var previous: String?
            for (index, row) in rows.enumerated() {
                guard let list = row["list"], let key = row["key"] else { throw LibraryFailure.invalid }
                if previous != list { job.progress.listCount += 1 }
                previous = list
                let last = index + 1 == rows.count || rows[index + 1]["list"] != list
                try db.rows("""
                    INSERT INTO settings(key,value)
                    SELECT ?,json_set(value,'$.number',CAST(? AS INTEGER),'$.last',json(?),
                        '$.entries',json(CASE WHEN ?='1' THEN (SELECT json_group_array(json(e.value))
                            FROM json_each(s.value,'$.entries') e WHERE e.value->>'$.incomplete'=1)
                        ELSE json_extract(value,'$.entries') END)) FROM settings s WHERE key=?
                    """, [ImportKeys.pending + String(index), String(job.progress.listCount), last ? "true" : "false",
                          incompleteOnly ? "1" : "0", key])
            }
            job.packets = rows.count
            try ImportKeys.store(job, ImportKeys.job, db)
            return job
        }
    }

    private func readyForImport(_ db: SQLite) throws {
        if let current = try importJob(), ![.completed, .cancelled].contains(current.progress.phase) {
            throw LibraryFailure.invalid
        }
        try db.rows("DELETE FROM settings WHERE key GLOB ?", [ImportKeys.negative + "*"])
        // Release targets of finished or cancelled lists without any remaining holes.
        try db.rows("""
            DELETE FROM settings WHERE key GLOB ? AND key NOT IN
              (SELECT ? || json_extract(value,'$.list') FROM settings WHERE key GLOB ?)
            """, [ImportKeys.target + "*", ImportKeys.target, ImportKeys.missing + "*"])
    }

    private func updateRetryCounts(_ progress: inout ImportProgress, _ db: SQLite) throws {
        let row = try db.rows("""
            SELECT count(*) AS total, count(*) FILTER (WHERE e.value->>'$.incomplete'=1) AS incomplete
            FROM settings s CROSS JOIN json_each(s.value,'$.entries') e WHERE s.key GLOB ?
            """, [ImportKeys.missing + "*"]).first
        progress.retryCount = row?["total"].flatMap(Int.init) ?? 0
        progress.incompleteRetryCount = row?["incomplete"].flatMap(Int.init) ?? 0
    }

    func importJob() throws -> ImportJob? {
        let db = try open()
        guard var job = try ImportKeys.read(ImportJob.self, ImportKeys.job, db) else { return nil }
        if job.progress.canRetry, job.progress.incompleteRetryCount == nil {
            try updateRetryCounts(&job.progress, db)
        }
        return job
    }

    func importPacket(_ job: ImportJob) throws -> ImportPacket {
        guard let packet = try ImportKeys.read(ImportPacket.self, ImportKeys.pending + String(job.cursor), open()) else {
            throw LibraryFailure.invalid
        }
        return packet
    }

    @discardableResult
    func setImportPhase(_ phase: ImportPhase, id: UUID) throws -> ImportJob? {
        let db = try open()
        return try db.transaction {
            guard var job = try importJob(), job.id == id else { return nil }
            guard ![.completed, .cancelled].contains(job.progress.phase) else { return job }
            if phase == .cancelled {
                try db.rows("DELETE FROM settings WHERE key GLOB ?", [ImportKeys.pending + "*"])
                try updateRetryCounts(&job.progress, db)
            }
            job.progress.phase = phase
            try ImportKeys.store(job, ImportKeys.job, db)
            return job
        }
    }

    /// One commit advances both the cursor and membership. A stale network response cannot cross a reset or pause.
    func commitImport(
        _ previous: ImportJob, packet: ImportPacket, answers: [ImportAnswer], searches: Int, speed: Double = 0
    ) throws -> ImportJob {
        let db = try open()
        return try db.transaction {
            guard var job = try importJob(), job.id == previous.id, job.cursor == previous.cursor,
                  job.progress.done == previous.progress.done, job.progress.phase == .running,
                  answers.count <= packet.entries.count else { throw CancellationError() }
            job.progress.playlist = packet.key == nil ? nil : packet.title
            job.progress.listNumber = packet.number
            job.progress.songsPerSecond = speed
            job.searches += searches
            var pending = packet
            pending.entries = Array(packet.entries.dropFirst(answers.count))
            let moreToSearch = pending.entries.contains { $0.reviewAfter == nil }
            var missed = packet
            missed.entries = try ImportKeys.read(ImportPacket.self, packet.missingKey, db)?.entries ?? []
            var matches: [(ImportEntry, ImportAnswer)] = []
            var phase: ImportPhase?
            var retryIndices = Set<Int>()
            for (entry, answer) in zip(packet.entries, answers) {
                switch answer {
                case .deferred(let reason, let catalogFailure):
                    var retry = entry
                    if catalogFailure { retry.catalogFailures = (entry.catalogFailures ?? 0) + 1 }
                    pending.entries.append(retry)
                    phase = phase ?? reason
                    continue
                case .incomplete(let date) where date != nil && moreToSearch && entry.reviewAfter == nil:
                    // Give later searches a chance to fill the cache or outlast a refused endpoint.
                    // This never waits on the clock, even when the entire packet finishes during cooldown.
                    var review = entry
                    review.reviewAfter = date
                    pending.entries.append(review)
                    continue
                case .missing, .incomplete:
                    var unresolved = entry
                    unresolved.catalogFailures = nil
                    unresolved.reviewAfter = nil
                    unresolved.incomplete = nil
                    if case .incomplete = answer {
                        unresolved.incomplete = true
                        job.progress.incompleteCount = job.progress.incomplete + 1
                    }
                    if job.retrying, let index = missed.entries.firstIndex(where: { $0.index == entry.index }) {
                        missed.entries[index] = unresolved
                    } else {
                        missed.entries.append(unresolved)
                    }
                case .stored, .online:
                    matches.append((entry, answer))
                    retryIndices.insert(entry.index)
                    job.progress.found += 1
                }
                job.progress.done += 1
            }
            if job.retrying { missed.entries.removeAll { retryIndices.contains($0.index) } }
            pending.entries.sort {
                if ($0.reviewAfter == nil) != ($1.reviewAfter == nil) { return $0.reviewAfter == nil }
                return $0.index < $1.index
            }
            let done = pending.entries.isEmpty
            try writeImport(matches, packet, done: done, job: &job, db)
            try rememberMisses(packet, answers, db)
            if missed.entries.isEmpty {
                try db.rows("DELETE FROM settings WHERE key=?", [packet.missingKey])
            } else {
                try ImportKeys.store(missed, packet.missingKey, db)
            }
            let key = ImportKeys.pending + String(job.cursor)
            if done {
                try db.rows("DELETE FROM settings WHERE key=?", [key])
                job.cursor += 1
            } else {
                try ImportKeys.store(pending, key, db)
            }
            if job.cursor == job.packets {
                job.progress.phase = .completed
                try updateRetryCounts(&job.progress, db)
                try db.rows("""
                    DELETE FROM settings WHERE rowid IN
                    (SELECT rowid FROM settings WHERE key GLOB ? ORDER BY rowid DESC LIMIT -1 OFFSET 100000)
                    """, [ImportKeys.cache + "*"])
            } else if let phase {
                job.progress.phase = phase
                job.backoff = min(7, job.backoff + 1)
                job.retryAfter = Date().addingTimeInterval(min(180, 2 * pow(2, Double(job.backoff))))
            } else {
                job.backoff = 0
                job.retryAfter = nil
            }
            try ImportKeys.store(job, ImportKeys.job, db)
            return job
        }
    }
}
