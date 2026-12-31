import Foundation

enum ImportPhase: String, Codable {
    case preparing, running, paused, interrupted, offline, rateLimited, completed, cancelled, failed
}

/// The durable cursor. The playlist data lives in bounded packets, never in the progress observed by views.
struct ImportJob: Codable {
    enum Kind: String, Codable { case playlist, favorites, profile }

    let id: UUID
    let kind: Kind
    let name: String
    var progress: ImportProgress
    var skipped = 0
    var playlists = 0
    var songs = 0
    var favorites = 0
    var added = 0
    var playlistID: String?
    var playlistTitle: String?
    var isPartial = false
    var cacheHits = 0
    var searches = 0
    var retrying = false
    var cursor = 0
    var packets = 0
    var backoff = 0
    var retryAfter: Date?

    var report: ImportReport? {
        let stop: ImportStop? = progress.phase == .cancelled ? .cancelled : nil
        switch kind {
        case .playlist:
            guard let playlistID else { return nil }
            return .playlist(PlaylistImportResult(
                playlistID: playlistID, title: playlistTitle ?? name, added: added,
                total: progress.total, isPartial: isPartial, stop: stop
            ))
        case .favorites:
            return .favorites(added: favorites, total: progress.total, stop: stop)
        case .profile:
            var result = ProfileImportResult(name: name, skipped: skipped)
            result.playlists = playlists
            result.songs = songs
            result.favorites = favorites
            result.stop = stop
            return .profile(result)
        }
    }
}

struct ImportEntry: Codable {
    let index: Int
    var line: SongLine?
    var track: OnlineTrack?
    // Absent in older checkpoints. Offline waits and server cooldowns do not spend this budget.
    var catalogFailures: Int?
    /// One final lookup at the back of this packet is possible if the endpoint cooldown expires in time.
    var reviewAfter: Date?
    /// Sparse retries distinguish unanswered catalogs from a confirmed miss.
    var incomplete: Bool?
    /// Bits for Deezer, YouTube and SoundCloud. Older packets default to all three.
    var pendingSites: Int?
}

/// The order of these entries is the order in the source, including gaps left by earlier attempts.
struct ImportPacket: Codable {
    let list: UUID
    let number: Int
    let title: String
    let key: String?
    let count: Int
    var entries: [ImportEntry]
    var last: Bool

    static let size = 128

    /// A sparse packet keeps its original key during a retry.
    var missingKey: String {
        ImportKeys.missing + list.uuidString + ":" + String(format: "%010d", (entries.first?.index ?? 0) / Self.size)
    }
}

/// A reservation starts after pre-existing items. The same offsets are reused after a crash or a late match.
struct ImportDestination: Codable {
    var playlistID: String?
    var position: Int64?
    var time: Int64?
    var countedBy: UUID?
    var deleted = false
}

enum ImportAnswer: Sendable {
    case stored(String)
    case online(OnlineTrack)
    case missing
    case incomplete(Date? = nil)
    case deferred(ImportPhase, catalogFailure: Bool = false)
}

/// These keys are private to this device. Sync allowlists other keys, and BackupExporter removes this prefix.
enum ImportKeys {
    static let root = "ios:import:v1:"
    static let job = root + "job"
    static let pending = root + "pending:"
    static let missing = root + "missing:"
    static let target = root + "target:"
    static let cache = root + "match:"
    static let verified = cache + "v2:"
    static let negative = root + "negative:"

    static func json<T: Encodable>(_ value: T) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }

    static func read<T: Decodable>(_ type: T.Type, _ key: String, _ db: SQLite) throws -> T? {
        guard let value = try db.rows("SELECT value FROM settings WHERE key=?", [key]).first?["value"] else { return nil }
        return try JSONDecoder().decode(type, from: Data(value.utf8))
    }

    static func store<T: Encodable>(_ value: T, _ key: String, _ db: SQLite) throws {
        try db.rows("INSERT OR REPLACE INTO settings(key,value) VALUES(?,?)", [key, try json(value)])
    }
}
