// What the tests of the sync talk to: a server in memory and devices with real databases.
import Foundation
import FoundationNetworking

let syncKey = "sone_" + String(repeating: "aB3_-", count: 8) + "xyz"
let syncServer = SyncServer(address: SyncServer.defaultAddress, token: syncKey)!
let firstList = String(repeating: "a", count: 32)
let secondList = String(repeating: "b", count: 32)

/// Checks what the real one checks.
final class SyncCloud: @unchecked Sendable {
    private struct Push: Decodable {
        let device_id: String
        let items: [SyncItem]
    }

    private(set) var items: [String: (item: SyncItem, seq: Int64)] = [:]
    private(set) var pushes = 0
    private(set) var pulls = 0
    private(set) var problems: [String] = []
    private var seq: Int64 = 0
    var refuses: (SyncItem) -> Bool = { _ in false }
    var maxItems = 200
    var status = 200
    var pageSize = 500

    func answer(_ request: URLRequest) async throws -> (Data, Int) { handle(request) }

    private func handle(_ request: URLRequest) -> (Data, Int) {
        guard status == 200 else { return (Data("no".utf8), status) }
        guard request.value(forHTTPHeaderField: "Authorization") == "Bearer \(syncKey)", request.url?.absoluteString.contains(syncKey) == false else {
            return (Data(), 401)
        }
        let path = request.url?.path ?? ""
        if path.hasSuffix("/me") { return (Data(#"{"profile_id":"p","display_name":"P","latest_seq":0}"#.utf8), 200) }
        if path.hasSuffix("/pull") {
            pulls += 1
            let since = Int64(URLComponents(string: request.url!.absoluteString)?.queryItems?.first { $0.name == "since" }?.value ?? "") ?? 0
            if since > seq { return page([], next: 0, more: true) }
            let new = items.values.filter { $0.seq > since }.sorted { $0.seq < $1.seq }
            let part = new.prefix(pageSize)
            return page(part.map(\.item), next: part.last?.seq ?? since, more: new.count > part.count)
        }
        pushes += 1
        guard let body = request.httpBody, body.count <= 1_048_576, let push = try? JSONDecoder().decode(Push.self, from: body) else {
            problems.append("body")
            return refusal(413, "body_too_large", nil)
        }
        guard push.items.count <= maxItems else { return refusal(413, "too_many_items", nil) }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        for (index, item) in push.items.enumerated() {
            let isValid = item.updatedAt >= 1_000_000_000_000 && item.updatedAt <= now + 86_400_000 && SyncEntity(rawValue: item.type) != nil
                && !item.id.isEmpty && item.id.count <= 512 && (item.deletedAt != nil || item.payload?.isObject == true)
                && item.deletedAt.map { $0 >= 1_000_000_000_000 && $0 <= item.updatedAt } != false
            if !isValid { problems.append("\(item.type) \(item.id)") }
            if !isValid || refuses(item) { return refusal(422, "invalid_item", index) }
        }
        var conflicts: [SyncItem] = []
        for var item in push.items {
            item.origin = push.device_id
            if let known = items[item.type + " " + item.id], known.item.updatedAt > item.updatedAt { conflicts.append(known.item) } else { put(item) }
        }
        let list = String(decoding: try! JSONEncoder().encode(conflicts), as: UTF8.self)
        return (Data(#"{"accepted":0,"rejected":0,"latest_seq":\#(seq),"conflicts":\#(list)}"#.utf8), 200)
    }

    func put(_ item: SyncItem) {
        seq += 1
        items[item.type + " " + item.id] = (item, seq)
    }

    func wipe() { (items, seq) = ([:], 0) }

    func item(_ type: SyncEntity, _ id: String) -> SyncItem? { items[type.rawValue + " " + id]?.item }
    func count(_ type: SyncEntity) -> Int { items.values.filter { $0.item.type == type.rawValue && $0.item.deletedAt == nil }.count }

    private func page(_ items: [SyncItem], next: Int64, more: Bool) -> (Data, Int) {
        let list = String(decoding: try! JSONEncoder().encode(items), as: UTF8.self)
        return (Data(#"{"items":\#(list),"next_since":\#(next),"latest_seq":\#(seq),"has_more":\#(more)}"#.utf8), 200)
    }

    private func refusal(_ status: Int, _ code: String, _ index: Int?) -> (Data, Int) {
        (Data(#"{"error":{"code":"\#(code)","message":""\#(index.map { ",\"item_index\":\($0)" } ?? "")}}"#.utf8), status)
    }
}

/// A library of its own. The stores show whatever they are told.
final class SyncDevice {
    let library: LibraryDatabase
    let cycle: SyncCycle
    let name: String
    var stores: [SyncEntity: [SyncLocal.Record]] = [.pinnedItem: [], .radioStation: []]
    var resume: SyncLocal.Resume?

    convenience init(_ name: String, _ folder: URL, _ cloud: SyncCloud) { self.init(name, folder, syncServer, cloud.answer) }

    init(_ name: String, _ folder: URL, _ server: SyncServer, _ send: @escaping SyncClient.Transport) {
        self.name = name
        library = LibraryDatabase(folder: folder.appendingPathComponent(UUID().uuidString, isDirectory: true))
        cycle = SyncCycle(client: SyncClient(server: server, device: name, send: send), library: library)
    }

    @discardableResult
    func rows(_ sql: String, _ args: [String?] = []) async throws -> [SQLRow] {
        try await library.sync(name) { try $0.db.rows(sql, args) }
    }

    func values(_ sql: String) async throws -> [String] { try await rows(sql).map { $0.values.sorted().joined(separator: "|") } }

    /// - Returns: Whether there was something to send.
    @discardableResult
    func sync() async throws -> (hasChanges: Bool, outcome: SyncCycle.Outcome) {
        let local = SyncLocal(stores: stores, resume: resume)
        let hasChanges = try await cycle.capture(local)
        let outcome = try await cycle.exchange(local)
        stores = outcome.stores
        try await cycle.confirm(stores)
        return (hasChanges, outcome)
    }

    func add(_ songs: Range<Int>) async throws {
        for n in songs {
            try await rows("""
            INSERT INTO tracks(source,external_id,source_url,title,artist,album,duration_sec,format,preview,added_at)
            VALUES('youtube',?,?,?,'Artist','Album',200.5,'opus',0,CAST(? AS INTEGER))
            """, ["v\(n)", "https://youtube.com/watch?v=v\(n)", "Song \(n)", String(1_700_000_000 + n)])
        }
    }

    func like(_ n: Int, at time: Int64 = 1_700_000_000_000) async throws {
        try await rows("INSERT INTO favorites(track_id,added_at) SELECT id,CAST(? AS INTEGER) FROM tracks WHERE external_id=?", [String(time), "v\(n)"])
    }

    func list(_ id: String, _ title: String, url: String? = nil, songs: [Int]) async throws {
        try await rows("INSERT INTO playlists(id,title,source_url) VALUES(?,?,?)", [id, title, url])
        for (place, n) in songs.enumerated() {
            try await rows("""
            INSERT INTO playlist_tracks(playlist_id,track_id,position,added_at)
            SELECT ?,id,CAST(? AS INTEGER),1700000000000 FROM tracks WHERE external_id=?
            """, [id, String(place), "v\(n)"])
        }
    }

    func songs(of list: String) async throws -> [String] {
        try await rows("""
        SELECT t.external_id AS id FROM playlist_tracks p JOIN tracks t ON t.id=p.track_id WHERE p.playlist_id=? ORDER BY p.position
        """, [list]).compactMap { $0["id"] }
    }

    func likes() async throws -> [String] {
        try await values("SELECT t.external_id FROM favorites f JOIN tracks t ON t.id=f.track_id ORDER BY 1")
    }
}
