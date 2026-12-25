import Foundation

/// The words of the sync server. The contract is `SYNC_PROTOCOL.md` in the repository of the server.
enum SyncEntity: String, CaseIterable, Sendable {
    case track, playlist
    case playlistTrack = "playlist_track"
    case favorite
    case pinnedItem = "pinned_item"
    case radioStation = "radio_station"
    case history, setting
    case playbackResume = "playback_resume"
}

/// One version of one thing. The newest `updatedAt` wins, whole.
struct SyncItem: Codable, Equatable, Sendable {
    /// A text, because a newer server may know more than `SyncEntity`.
    let type: String
    let id: String
    /// Nil for a deleted item.
    var payload: SyncValue?
    /// In milliseconds, as everything here.
    var updatedAt: Int64
    var deletedAt: Int64?
    /// The device that wrote it. Only in answers.
    var origin: String?

    private enum CodingKeys: String, CodingKey {
        case type = "entity_type", id = "entity_id", payload, updatedAt = "updated_at", deletedAt = "deleted_at"
        case origin = "device_id"
    }
}

/// Any JSON. Fields that this version does not know survive a round trip.
enum SyncValue: Codable, Equatable, Sendable {
    case null, bool(Bool), int(Int64), double(Double), string(String), array([SyncValue]), object([String: SyncValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let text = try? container.decode(String.self) {
            self = .string(text)
        } else if let number = try? container.decode(Int64.self) {
            self = .int(number)
        } else if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else if let isTrue = try? container.decode(Bool.self) {
            self = .bool(isTrue)
        } else if let object = try? container.decode([String: SyncValue].self) {
            self = .object(object)
        } else {
            self = .array(try container.decode([SyncValue].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    /// 12.0 and 12 are the same number, whoever wrote it.
    static func number(_ value: Double) -> SyncValue {
        guard value.isFinite else { return .int(0) }
        return value == value.rounded() && abs(value) < 9e15 ? .int(Int64(value)) : .double(value)
    }

    static func optional(_ text: String?) -> SyncValue { text.map(SyncValue.string) ?? .null }

    subscript(_ key: String) -> SyncValue {
        if case .object(let fields) = self { return fields[key] ?? .null }
        return .null
    }

    var isObject: Bool {
        if case .object = self { return true }
        return false
    }

    var string: String? {
        if case .string(let text) = self { return text }
        return nil
    }

    var double: Double? {
        switch self {
        case .int(let value): return Double(value)
        case .double(let value): return value
        default: return nil
        }
    }

    /// Nil for a number that no list and no clock of this app reaches.
    var int: Int? { double.flatMap { abs($0) < 9e15 ? Int($0) : nil } }

    var list: [SyncValue] {
        if case .array(let values) = self { return values }
        return []
    }

    /// Always the same text for the same value.
    var text: String { (try? SyncJSON.encoder.encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? "null" }

    init?(text: String) {
        guard let value = try? JSONDecoder().decode(SyncValue.self, from: Data(text.utf8)) else { return nil }
        self = value
    }
}

enum SyncJSON {
    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }()
}

enum SyncFailure: Error, Equatable {
    /// The token is wrong or was revoked.
    case unauthorized
    /// One item is not welcome: its place in the push.
    case item(Int)
    /// The push has to be divided.
    case tooLarge
    /// Anything else that is not a success.
    case status(Int)
    case unexpected
}

/// Where a profile lives and the key to it.
struct SyncServer: Equatable, Identifiable, Sendable {
    static let defaultAddress = "https://sone-sync.eg-dim4ik.workers.dev"
    static let scheme = "sone"

    let url: URL
    let token: String

    var id: String { url.absoluteString }
    var host: String { url.host() ?? "" }

    /// Nil for an address without TLS, and for a token of another form.
    init?(address: String, token: String) {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard token.range(of: "^sone_[A-Za-z0-9_-]{43}$", options: .regularExpression) != nil,
              let parts = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.scheme?.lowercased() == "https", let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil else { return nil }
        var clean = URLComponents()
        clean.scheme = "https"
        clean.host = host.lowercased()
        clean.port = parts.port
        clean.path = String(parts.path.reversed().drop { $0 == "/" }.reversed())
        guard let url = clean.url else { return nil }
        self.url = url
        self.token = token
    }

    /// `sone://sync?url=…&token=…`
    init?(link: String) {
        guard let parts = URLComponents(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.scheme?.lowercased() == Self.scheme, parts.host?.lowercased() == "sync" else { return nil }
        let fields = parts.queryItems ?? []
        guard let address = fields.first(where: { $0.name == "url" })?.value,
              let token = fields.first(where: { $0.name == "token" })?.value else { return nil }
        self.init(address: address, token: token)
    }

    /// What somebody pasted: a whole link, or only the token.
    /// - Parameter address: For a token. Empty stands for the server of the project.
    init?(input: String, address: String) {
        if input.contains("://") {
            self.init(link: input)
        } else {
            let isEmpty = address.allSatisfy(\.isWhitespace)
            self.init(address: isEmpty ? Self.defaultAddress : address, token: input)
        }
    }
}

/// Divides a push. The limits lie below those of the server, which are 200 items and 1 MiB.
enum SyncBatch {
    static let maxItems = 150
    static let maxBytes = 750_000
    static let maxItemBytes = 32 * 1024

    struct Packed: Sendable {
        let item: SyncItem
        let data: Data
    }

    /// - Returns: The parts in the order of `items`, and what no server would take.
    static func split(_ items: [SyncItem]) -> (parts: [[Packed]], oversized: [SyncItem]) {
        var parts: [[Packed]] = []
        var oversized: [SyncItem] = []
        var size = 0
        for item in items {
            guard let data = try? SyncJSON.encoder.encode(item), data.count <= maxItemBytes else {
                oversized.append(item)
                continue
            }
            if parts.isEmpty || parts[parts.count - 1].count == maxItems || size + data.count + 1 > maxBytes {
                parts.append([])
                // Room for the names of the device around the items.
                size = 1024
            }
            parts[parts.count - 1].append(Packed(item: item, data: data))
            size += data.count + 1
        }
        return (parts, oversized)
    }
}
