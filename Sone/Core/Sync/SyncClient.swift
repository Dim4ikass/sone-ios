import Foundation

/// Talks to the server. Knows nothing about the library.
struct SyncClient: Sendable {
    struct Profile: Decodable, Sendable {
        let id: String
        let name: String

        private enum CodingKeys: String, CodingKey { case id = "profile_id", name = "display_name" }
    }

    struct Page: Decodable, Sendable {
        let items: [SyncItem]
        let next: Int64
        let hasMore: Bool

        private enum CodingKeys: String, CodingKey { case items, next = "next_since", hasMore = "has_more" }
    }

    struct Receipt: Sendable {
        var conflicts: [SyncItem] = []
        var accepted: [SyncItem] = []
        /// Left out, so that they do not hold up the others.
        var rejected: [SyncItem] = []
    }

    private struct Refusal: Decodable {
        struct Reason: Decodable {
            let code: String
            let item_index: Int?
        }

        let error: Reason
    }

    private struct Answer: Decodable { let conflicts: [SyncItem] }

    /// Status and body, whatever the status is.
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, Int)

    static let pageSize = 500

    let server: SyncServer
    let device: String
    var send: Transport = { try await HTTP.exchange($0) }

    func profile() async throws -> Profile { try decode(await ask("v1/me")) }

    func pull(since: Int64) async throws -> Page {
        try decode(await ask("v1/sync/pull?since=\(since)&limit=\(Self.pageSize)"))
    }

    /// One bad item does not hold up the others: it is left out, and the rest goes again.
    func push(_ part: [SyncBatch.Packed]) async throws -> Receipt {
        var receipt = Receipt()
        var rest = part
        while !rest.isEmpty {
            do {
                let answer: Answer = try decode(await ask("v1/sync/push", body: body(rest)))
                receipt.conflicts += answer.conflicts
                receipt.accepted += rest.map(\.item)
                return receipt
            } catch SyncFailure.item(let index) where rest.indices.contains(index) {
                let item = rest.remove(at: index).item
                DiagnosticLog.shared.add(.error, .sync, "push: item of type \(item.type) refused")
                receipt.rejected.append(item)
            } catch SyncFailure.tooLarge {
                guard rest.count > 1 else {
                    DiagnosticLog.shared.add(.error, .sync, "push: item of type \(rest[0].item.type) too large")
                    receipt.rejected.append(rest[0].item)
                    return receipt
                }
                for half in [rest.prefix(rest.count / 2), rest.dropFirst(rest.count / 2)] {
                    let other = try await push(Array(half))
                    receipt.conflicts += other.conflicts
                    receipt.accepted += other.accepted
                    receipt.rejected += other.rejected
                }
                return receipt
            }
        }
        return receipt
    }

    /// The items are encoded already, their size was counted.
    private func body(_ items: [SyncBatch.Packed]) -> Data {
        var data = Data("{\"device_id\":\(SyncValue.string(device).text),\"device_name\":\"iPhone\",\"platform\":\"ios\",\"items\":[".utf8)
        for (index, item) in items.enumerated() {
            if index > 0 { data.append(UInt8(ascii: ",")) }
            data.append(item.data)
        }
        data.append(contentsOf: Data("]}".utf8))
        return data
    }

    private func ask(_ path: String, body: Data? = nil, timeout: TimeInterval = 30) async throws -> Data {
        guard let url = URL(string: server.url.absoluteString + "/" + path) else { throw SyncFailure.unexpected }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.setValue("Bearer \(server.token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpMethod = "POST"
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, status) = try await send(request)
        guard status != 200 else { return data }
        throw Self.failure(status, data)
    }

    static func failure(_ status: Int, _ data: Data) -> SyncFailure {
        let reason = (try? JSONDecoder().decode(Refusal.self, from: data))?.error
        switch status {
        case 401: return .unauthorized
        case 413, 422:
            if let index = reason?.item_index { return .item(index) }
            return status == 413 ? .tooLarge : .status(status)
        default: return .status(status)
        }
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw SyncFailure.unexpected }
    }
}

/// Short-lived Connect requests never enter the sync journal or its retry queue.
extension SyncClient {
    struct Receiver: Decodable, Identifiable, Equatable, Sendable {
        let device_id, device_name, platform: String
        let playing: Bool
        let volume: Double
        let title, artist: String?
        let last_seen_at: Int64?
        let queue: RemoteQueue?
        let accepted_handoff: String?
        let supports_handoff: Bool?
        var id: String { device_id }
    }

    struct RemoteQueue: Decodable, Equatable, Sendable {
        struct Item: Decodable, Equatable, Sendable {
            let id, title: String
            let artist: String?
        }
        let revision: String
        let items: [Item]
        let index, position_ms: Int

        var valid: Bool {
            !revision.isEmpty && revision.utf8.count <= 128 && items.count <= 50 &&
                items.indices.contains(index) && (0...86_400_000).contains(position_ms)
        }
    }

    enum Control: String, Encodable, Sendable {
        case play, pause, previous, next, volume
        case move = "queue_move", remove = "queue_remove", jump = "queue_jump"
        case handoff, take = "handoff_pause"
    }

    struct Order: Equatable, Sendable {
        let id = UUID()
        let target: String
        let action: Control
        var volume: Double? = nil
        var revision: String? = nil
        var index: Int? = nil
        var to: Int? = nil
        var trackID: String? = nil
        var position: Int? = nil

        var valid: Bool {
            if action == .volume { return (0...1).contains(volume ?? -1) }
            guard volume == nil else { return false }
            switch action {
            case .handoff:
                return ConnectTrack.valid(trackID ?? "") && (0...86_400_000).contains(position ?? -1)
            case .jump, .remove, .move, .take:
                guard let revision, !revision.isEmpty, revision.utf8.count <= 128,
                      let index, (0..<50).contains(index) else { return false }
                if action == .move { return (0..<50).contains(to ?? -1) && to != index }
                return to == nil
            default: return true
            }
        }
    }

    private struct Roster: Decodable { let devices: [Receiver]; let server_time: Int64? }
    private struct Confirmation: Decodable { let ok: Bool }
    private struct Command: Encodable {
        let command_id, source_id, target_id: String
        let action: Control
        let volume: Double?
        let revision: String?
        let index, to: Int?
        let track_id: String?
        let position_ms: Int?
    }

    /// Only read-only presence requests can be recovered automatically.
    static func canRetryRoster(_ error: Error) -> Bool {
        if case SyncFailure.status(let code) = error { return code == 408 || (500...599).contains(code) }
        guard let failure = error as? URLError else { return false }
        switch failure.code {
        case .networkConnectionLost, .notConnectedToInternet, .timedOut, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed:
            return true
        default: return false
        }
    }

    func receivers(fresh: Bool = false) async throws -> [Receiver] {
        let roster: Roster = try decode(await ask("v1/connect/devices", timeout: 7))
        var seen = Set<String>()
        let cutoff = max(0, roster.server_time ?? 0)
        return roster.devices.filter {
            if fresh {
                guard let seenAt = $0.last_seen_at, cutoff > 0, seenAt > 0, seenAt <= cutoff,
                      cutoff - seenAt <= 12_000 else { return false }
            }
            return $0.platform == "windows" && !$0.id.isEmpty && $0.id != device &&
            ($0.queue?.valid ?? true) && (0...1).contains($0.volume) && seen.insert($0.id).inserted
        }
    }

    func control(_ order: Order) async throws {
        guard !order.target.isEmpty, order.target != device, order.valid else { throw SyncFailure.unexpected }
        let command = Command(command_id: order.id.uuidString.lowercased(), source_id: device,
                              target_id: order.target, action: order.action, volume: order.volume,
                              revision: order.revision, index: order.index, to: order.to,
                              track_id: order.trackID, position_ms: order.position)
        let answer: Confirmation = try decode(await ask("v1/connect/command", body: JSONEncoder().encode(command), timeout: 7))
        guard answer.ok else { throw SyncFailure.unexpected }
    }
}
