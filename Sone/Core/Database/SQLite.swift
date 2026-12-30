import Foundation
import SQLite3

enum LibraryFailure: Error {
    case sqlite(Int32), invalid, newer, missingResource
}

typealias SQLRow = [String: String]

/// Confined to LibraryDatabase's serial executor. Temporary connections never escape an import.
final class SQLite {
    private let handle: OpaquePointer

    init(_ path: String, readOnly: Bool = false) throws {
        var pointer: OpaquePointer?
        let flags = readOnly ? SQLITE_OPEN_READONLY : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE)
        let result = sqlite3_open_v2(path, &pointer, flags, nil)
        guard result == SQLITE_OK, let connection = pointer else {
            sqlite3_close_v2(pointer)
            throw LibraryFailure.sqlite(result)
        }
        handle = connection
        sqlite3_busy_timeout(connection, 10000)
        try script("PRAGMA trusted_schema=OFF; PRAGMA foreign_keys=ON; PRAGMA synchronous=NORMAL;")
    }

    deinit { sqlite3_close_v2(handle) }

    /// Only bundled scripts and constant SQL are executed as batches.
    func script(_ sql: String) throws {
        let code = sqlite3_exec(handle, sql, nil, nil, nil)
        guard code == SQLITE_OK else { throw LibraryFailure.sqlite(code) }
    }

    @discardableResult
    func rows(_ sql: String, _ args: [String?] = []) throws -> [SQLRow] {
        var records: [SQLRow] = []
        try forEachRow(sql, args) { records.append($0) }
        return records
    }

    /// A snapshot can contain hundreds of thousands of rows. Build the models without a second copy of the table.
    func forEachRow(_ sql: String, _ args: [String?] = [], _ consume: (SQLRow) throws -> Void) throws {
        var pointer: OpaquePointer?
        let result = sqlite3_prepare_v2(handle, sql, -1, &pointer, nil)
        guard result == SQLITE_OK, let statement = pointer else { throw LibraryFailure.sqlite(result) }
        defer { sqlite3_finalize(statement) }
        guard Int(sqlite3_bind_parameter_count(statement)) == args.count else { throw LibraryFailure.invalid }
        for (index, value) in args.enumerated() {
            let slot = Int32(index + 1)
            let code: Int32
            if let value = value {
                guard !value.utf8.contains(0) else { throw LibraryFailure.invalid }
                code = sqlite3_bind_text(statement, slot, value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            } else {
                code = sqlite3_bind_null(statement, slot)
            }
            guard code == SQLITE_OK else { throw LibraryFailure.sqlite(code) }
        }
        // The same for every row, and a library has thousands of them.
        let names = try (0..<sqlite3_column_count(statement)).map { column -> String in
            guard let name = sqlite3_column_name(statement, column) else { throw LibraryFailure.invalid }
            return String(cString: name)
        }
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { return }
            guard code == SQLITE_ROW else { throw LibraryFailure.sqlite(code) }
            var row: SQLRow = [:]
            for (index, name) in names.enumerated() {
                let i = Int32(index)
                guard sqlite3_column_type(statement, i) != SQLITE_NULL else { continue }
                guard let text = sqlite3_column_text(statement, i) else { throw LibraryFailure.invalid }
                let bytes = UnsafeBufferPointer(start: text, count: Int(sqlite3_column_bytes(statement, i)))
                guard let value = String(bytes: bytes, encoding: .utf8), !value.utf8.contains(0) else {
                    throw LibraryFailure.invalid
                }
                row[name] = value
            }
            try consume(row)
        }
    }

    func transaction<T>(_ block: () throws -> T) throws -> T {
        try script("BEGIN IMMEDIATE")
        do {
            let value = try block()
            try script("COMMIT")
            return value
        } catch {
            try? script("ROLLBACK")
            throw error
        }
    }

    func version() throws -> Int {
        guard let value = try rows("PRAGMA user_version").first?["user_version"],
              let version = Int(value), version >= 0 else { throw LibraryFailure.invalid }
        guard version <= 7 else { throw LibraryFailure.newer }
        return version
    }

    func check() throws {
        guard try rows("PRAGMA integrity_check(1)") == [["integrity_check": "ok"]],
              try rows("PRAGMA foreign_key_check").isEmpty else { throw LibraryFailure.invalid }
    }

    func migrate() throws {
        try script("PRAGMA journal_mode=WAL")
        let current = try version()
        for number in 1...7 where number > current {
            guard let url = Bundle.main.url(forResource: "00\(number)", withExtension: "sql") else {
                throw LibraryFailure.missingResource
            }
            let sql = try String(contentsOf: url, encoding: .utf8)
            if number == 2 || number == 4 {
                try script("PRAGMA foreign_keys=OFF")
                do {
                    try transaction {
                        try script(sql)
                        guard try rows("PRAGMA foreign_key_check").isEmpty else { throw LibraryFailure.invalid }
                    }
                } catch {
                    try? script("PRAGMA foreign_keys=ON")
                    throw error
                }
                try script("PRAGMA foreign_keys=ON")
            } else {
                try script(sql)
            }
            guard try version() == number else { throw LibraryFailure.invalid }
        }
    }
}

actor LibraryDatabase {
    static let shared = LibraryDatabase()
    private var connection: SQLite?
    private let folder: URL

    /// - Parameter folder: Another one only for tests.
    init(folder: URL = LibraryDatabase.folder) { self.folder = folder }

    private static let folder = URL.applicationSupportDirectory.appendingPathComponent("Sone", isDirectory: true)
    private static let name = "sone.db"

    func open() throws -> SQLite {
        if let connection = connection { return connection }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let db = try SQLite(folder.appendingPathComponent(Self.name).path)
        try db.migrate()
        connection = db
        return db
    }

    /// Everything of the sync goes through here, so that it never runs beside another change.
    func sync<T: Sendable>(_ device: String, _ work: @Sendable (SyncJournal) throws -> T) throws -> T {
        try work(SyncJournal(open(), device: device))
    }

    /// Deletes the library and starts again with an empty one.
    func reset() throws {
        connection = nil
        for suffix in ["", "-wal", "-shm"] {
            let file = folder.appendingPathComponent(Self.name + suffix)
            if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
        }
        _ = try open()
    }
}
