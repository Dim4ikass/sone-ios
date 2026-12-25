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

    private func ask(_ path: String, body: Data? = nil) async throws -> Data {
        guard let url = URL(string: server.url.absoluteString + "/" + path) else { throw SyncFailure.unexpected }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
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
