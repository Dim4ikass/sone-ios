import Foundation

/// One round: note what has changed here, take what is new on the server, bring it into the library, send the rest. Works
/// off the main actor.
struct SyncCycle: Sendable {
    struct Outcome: Sendable {
        /// Kinds of the library that look different now.
        var changed: Set<SyncEntity> = []
        /// What the stores outside of the library should show.
        var stores: [SyncEntity: [SyncLocal.Record]] = [:]
        var resume: SyncResume?
    }

    let client: SyncClient
    var library = LibraryDatabase.shared

    private var device: String { client.device }

    /// - Returns: Whether something waits for the server.
    func capture(_ local: SyncLocal) async throws -> Bool { try await library.sync(device) { try $0.capture(local) } }

    /// Call after `capture`. When it fails, whatever has arrived stays, and the next round goes on from there.
    func exchange(_ local: SyncLocal) async throws -> Outcome {
        var outcome = Outcome()
        try await pull()
        outcome.changed = try await library.sync(device) { try $0.link(local) }
        // What was changed elsewhere in the meantime may lead to one more change here, but not to an endless talk.
        for _ in 0..<3 {
            guard try await push() else { break }
            try await pull()
            outcome.changed.formUnion(try await library.sync(device) { try $0.link(local) })
        }
        (outcome.stores, outcome.resume) = try await library.sync(device) { (try $0.stores(), try $0.resume()) }
        return outcome
    }

    /// The stores show this now.
    func confirm(_ stores: [SyncEntity: [SyncLocal.Record]]) async throws {
        guard !stores.isEmpty else { return }
        try await library.sync(device) { try $0.confirm(stores) }
    }

    private func pull() async throws {
        var since = try await library.sync(device) { try $0.cursor }
        while true {
            try Task.checkCancellation()
            let page = try await client.pull(since: since)
            try await library.sync(device) { try $0.receive(page.items, next: page.next) }
            guard page.hasMore else { return }
            // A server that leads nowhere must not be asked forever.
            guard page.next != since else { throw SyncFailure.unexpected }
            since = page.next
        }
    }

    /// - Returns: Whether there was something to send.
    private func push() async throws -> Bool {
        var hasSent = false
        while true {
            let items = try await library.sync(device) { try $0.outgoing(limit: SyncBatch.maxItems * 4) }
            guard !items.isEmpty else { return hasSent }
            hasSent = true
            let (parts, oversized) = SyncBatch.split(items)
            if !oversized.isEmpty {
                let kinds = Set(oversized.map(\.type)).sorted().joined(separator: ", ")
                DiagnosticLog.shared.add(.error, .sync, "push: \(oversized.count) items above 32 KB left out (\(kinds))")
                try await library.sync(device) { try $0.finish(accepted: [], rejected: oversized, conflicts: []) }
            }
            for part in parts {
                try Task.checkCancellation()
                let receipt = try await client.push(part)
                try await library.sync(device) {
                    try $0.finish(accepted: receipt.accepted, rejected: receipt.rejected, conflicts: receipt.conflicts)
                }
            }
        }
    }
}

/// Pins, radio stations and the place of playback: they lie outside of the library, so the journal only says what they
/// should be, and hears later what became of it.
extension SyncJournal {
    /// In the order of the screen. A pin whose playlist is not here has to wait.
    func stores() throws -> [SyncEntity: [SyncLocal.Record]] {
        var stores: [SyncEntity: [SyncLocal.Record]] = [.pinnedItem: [], .radioStation: []]
        for row in try db.rows("""
        SELECT type,id,payload FROM sync_items WHERE type IN('pinned_item','radio_station') AND deleted_at IS NULL
          AND (id NOT GLOB 'home/playlist/*' OR EXISTS(SELECT 1 FROM playlists p WHERE p.id=substr(sync_items.id,15)))
        ORDER BY type,CASE type WHEN 'pinned_item' THEN CAST(payload->>'position' AS INTEGER)
          ELSE -CAST(payload->>'added_at' AS INTEGER) END,id
        """) {
            guard let type = row["type"].flatMap(SyncEntity.init(rawValue:)), let id = row["id"],
                  let value = row["payload"].flatMap(SyncValue.init(text:)) else { continue }
            stores[type, default: []].append(SyncLocal.Record(id: id, value: value))
        }
        return stores
    }

    /// Everything else of these kinds is not here, which does not mean that the user has deleted it.
    func confirm(_ stores: [SyncEntity: [SyncLocal.Record]]) throws {
        try db.transaction {
            for (type, records) in stores {
                let shown = SyncValue.array(records.map { .object(["id": .string($0.id), "local": .string($0.value.text)]) }).text
                try db.rows("""
                UPDATE sync_items SET local=(SELECT value->>'local' FROM json_each(?) WHERE value->>'id'=sync_items.id)
                WHERE type=? AND dirty=0
                """, [shown, type.rawValue])
            }
        }
    }

    /// Nil unless another device was the last one to play something.
    func resume() throws -> SyncResume? {
        guard let row = try db.rows("""
        SELECT payload,updated_at FROM sync_items WHERE type='playback_resume' AND id='current' AND dirty=0
          AND deleted_at IS NULL AND origin IS NOT ?
        """, [device]).first, let value = row["payload"].flatMap(SyncValue.init(text:)),
              let time = Int64(row["updated_at"] ?? "") else { return nil }
        let keys = SyncValue.array(SyncResume.keys(in: value).map(SyncValue.string)).text
        let known = try db.rows("""
        SELECT key,track FROM temp.sync_keys WHERE key IN(SELECT value FROM json_each(?))
        """, [keys])
        let ids = Dictionary(known.map { ($0["key"] ?? "", $0["track"] ?? "") }) { a, _ in a }
        guard var resume = SyncResume(value, updatedAt: time, ids: ids) else { return nil }
        if resume.station == nil {
            guard let id = resume.trackID, let row = try db.rows("""
            SELECT \(LibraryDatabase.trackColumns) FROM tracks t WHERE t.id=?
            """, [id]).first, let track = LibraryDatabase.track(row) else { return nil }
            resume.track = track
        }
        return resume
    }
}
