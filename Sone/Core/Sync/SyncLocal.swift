import Foundation

/// What lies outside of the library and takes part in the sync, as it is at one moment.
struct SyncLocal: Sendable {
    struct Record: Equatable, Sendable {
        let id: String
        let value: SyncValue
    }

    struct Resume: Sendable {
        let place: PlaybackMemory.Place
        let queue: PlaybackMemory.Queue?
        let savedAt: Date
    }

    /// Pins and radio stations, in the order of the screen. A kind that is missing here was not looked at.
    var stores: [SyncEntity: [Record]] = [:]
    /// Nil when it is not to be sent this time.
    var resume: Resume?
    /// The song that is being listened to belongs to the history when it is over.
    var listeningSince: Date?
    /// When the user has changed something for the last time. Nil when nobody noticed.
    var changedAt: Date?
}

/// Playback of another device that can go on here.
struct SyncResume: Equatable, Sendable {
    let updatedAt: Int64
    var memory: PlaybackMemory.Queue
    var trackID: String?
    var position: TimeInterval
    var station: RadioStation?
    /// Resolved by the database before the offer is published, even if the player is still empty.
    var track: Track?
}

extension RadioStation {
    /// A picture inside of an address has no place in the sync.
    private static let maxAddress = 2048

    /// - Parameter hasID: Where the ID of the item does not name the station.
    func syncValue(hasID: Bool) -> SyncValue {
        var fields: [String: SyncValue] = [
            "name": .string(name), "stream": .string(stream.absoluteString), "country": .string(country),
            "codec": .string(codec), "bitrate": .int(Int64(bitrate)), "tags": .array(tags.map(SyncValue.string)),
            "logo": .optional(logo.flatMap { $0.hasPrefix("http") && $0.utf8.count <= Self.maxAddress ? $0 : nil })
        ]
        if hasID { fields["id"] = .string(id) }
        return .object(fields)
    }

    /// Nil for a station that cannot be played.
    init?(_ value: SyncValue, id: String? = nil) {
        guard let name = value["name"].string, let address = value["stream"].string, let stream = URL(string: address),
              ["http", "https"].contains(stream.scheme?.lowercased() ?? "") else { return nil }
        self.init(
            id: id ?? value["id"].string ?? address, name: name, stream: stream, logo: value["logo"].string,
            country: value["country"].string ?? "", codec: value["codec"].string ?? "", bitrate: value["bitrate"].int ?? 0,
            tags: value["tags"].list.compactMap(\.string)
        )
    }
}

extension SyncLocal.Resume {
    static let maxTracks = 200
    /// Below the limit of the server, which counts the names around it too.
    private static let maxBytes = 30_000

    /// - Parameter keys: Shared names of the songs by their ID here. Songs without one, such as suggestions that nobody has
    ///   played, are left out.
    func syncValue(keys: [String: String]) -> SyncValue? {
        let track = place.trackID.flatMap { keys[$0] }
        guard track != nil || place.station != nil else { return nil }
        var fields: [String: SyncValue] = ["position_sec": .number((place.position * 10).rounded() / 10)]
        fields["track"] = .optional(track)
        fields["station"] = place.station?.syncValue(hasID: true) ?? .null
        fields["queue"] = .null
        var count = Self.maxTracks
        while count > 0, let queue, let part = Self.part(of: queue, count: count, keys: keys) {
            fields["queue"] = part
            if SyncValue.object(fields).text.utf8.count <= Self.maxBytes { break }
            fields["queue"] = .null
            count /= 2
        }
        return .object(fields)
    }

    /// The songs around the current one, with new numbers.
    private static func part(of queue: PlaybackMemory.Queue, count: Int, keys: [String: String]) -> SyncValue? {
        let places = queue.order.indices.filter { place in
            queue.list.indices.contains(queue.order[place]) && keys[queue.list[queue.order[place]].id] != nil
        }
        guard let current = places.firstIndex(where: { $0 >= queue.index }) ?? places.indices.last else { return nil }
        let start = max(0, min(current - count / 2, places.count - count))
        let order = places[start..<min(places.count, start + count)].map { queue.order[$0] }
        let list = order.sorted()
        let numbers = Dictionary(list.enumerated().map { ($1, $0) }) { first, _ in first }
        return .object([
            "list": .array(list.map { position in
                let entry = queue.list[position]
                var fields = ["track": SyncValue.optional(keys[entry.id])]
                if let id = entry.playlistID { fields["playlist_id"] = .string(id) }
                return .object(fields)
            }),
            "order": .array(order.map { .int(Int64(numbers[$0] ?? 0)) }),
            "index": .int(Int64(current - start)),
            "shuffle": .string(queue.shuffle.rawValue), "repeat": .string(queue.repeatMode.rawValue)
        ])
    }
}

extension SyncResume {
    /// Keep the exact occurrence in a shuffled queue. Never apply the position to a different song.
    func playbackQueue(from found: [Track]) -> PlaybackQueue? {
        let tracks = Dictionary(found.map { ($0.id, $0) }) { first, _ in first }
        guard let trackID, let track = tracks[trackID] else { return nil }
        var queue = PlaybackQueue(memory, tracks: tracks) ?? PlaybackQueue()
        if queue.current?.id != trackID { queue.select(trackID) }
        if queue.current?.id != trackID { queue.start([track], at: 0) }
        return queue
    }

    /// The shared names of all songs in it.
    static func keys(in value: SyncValue) -> [String] {
        [value["track"].string].compactMap { $0 } + value["queue"]["list"].list.compactMap { $0["track"].string }
    }

    /// - Parameter ids: IDs of the songs here by their shared names. Nil when nothing of it is known here.
    init?(_ value: SyncValue, updatedAt: Int64, ids: [String: String]) {
        let queue = value["queue"]
        let track = value["track"].string.flatMap { ids[$0] }
        let station = RadioStation(value["station"])
        guard track != nil || station != nil else { return nil }
        var memory = PlaybackMemory.Queue()
        // A song that is missing here keeps its place with an ID that nobody has. `PlaybackQueue` leaves it out.
        memory.list = queue["list"].list.map {
            PlaybackMemory.Queue.Entry(id: $0["track"].string.flatMap { ids[$0] } ?? "", playlistID: $0["playlist_id"].string)
        }
        memory.order = queue["order"].list.compactMap(\.int)
        memory.index = queue["index"].int ?? 0
        memory.shuffle = queue["shuffle"].string.flatMap(ShuffleMode.init(rawValue:)) ?? .off
        memory.repeatMode = queue["repeat"].string.flatMap(RepeatMode.init(rawValue:)) ?? .off
        self.init(
            updatedAt: updatedAt, memory: memory, trackID: track, position: max(0, value["position_sec"].double ?? 0),
            station: station
        )
    }
}

/// SHA-256 names a file by its path, on every platform alike. CryptoKit is missing on Windows, where the tests run.
enum SyncHash {
    private static let constants: [UInt32] = [
        0x428A_2F98, 0x7137_4491, 0xB5C0_FBCF, 0xE9B5_DBA5, 0x3956_C25B, 0x59F1_11F1, 0x923F_82A4, 0xAB1C_5ED5,
        0xD807_AA98, 0x1283_5B01, 0x2431_85BE, 0x550C_7DC3, 0x72BE_5D74, 0x80DE_B1FE, 0x9BDC_06A7, 0xC19B_F174,
        0xE49B_69C1, 0xEFBE_4786, 0x0FC1_9DC6, 0x240C_A1CC, 0x2DE9_2C6F, 0x4A74_84AA, 0x5CB0_A9DC, 0x76F9_88DA,
        0x983E_5152, 0xA831_C66D, 0xB003_27C8, 0xBF59_7FC7, 0xC6E0_0BF3, 0xD5A7_9147, 0x06CA_6351, 0x1429_2967,
        0x27B7_0A85, 0x2E1B_2138, 0x4D2C_6DFC, 0x5338_0D13, 0x650A_7354, 0x766A_0ABB, 0x81C2_C92E, 0x9272_2C85,
        0xA2BF_E8A1, 0xA81A_664B, 0xC24B_8B70, 0xC76C_51A3, 0xD192_E819, 0xD699_0624, 0xF40E_3585, 0x106A_A070,
        0x19A4_C116, 0x1E37_6C08, 0x2748_774C, 0x34B0_BCB5, 0x391C_0CB3, 0x4ED8_AA4A, 0x5B9C_CA4F, 0x682E_6FF3,
        0x748F_82EE, 0x78A5_636F, 0x84C8_7814, 0x8CC7_0208, 0x90BE_FFFA, 0xA450_6CEB, 0xBEF9_A3F7, 0xC671_78F2
    ]

    /// 64 hexadecimal digits.
    static func hex(_ text: String) -> String {
        var bytes = [UInt8](text.utf8)
        let length = UInt64(bytes.count) * 8
        bytes.append(0x80)
        while bytes.count % 64 != 56 { bytes.append(0) }
        for shift in stride(from: 56, through: 0, by: -8) { bytes.append(UInt8(truncatingIfNeeded: length >> UInt64(shift))) }

        var state: [UInt32] = [
            0x6A09_E667, 0xBB67_AE85, 0x3C6E_F372, 0xA54F_F53A,
            0x510E_527F, 0x9B05_688C, 0x1F83_D9AB, 0x5BE0_CD19
        ]
        func turn(_ value: UInt32, _ count: UInt32) -> UInt32 { value >> count | value << (32 - count) }
        for start in stride(from: 0, to: bytes.count, by: 64) {
            var words = [UInt32](repeating: 0, count: 16)
            for i in 0..<64 { words[i / 4] = words[i / 4] << 8 | UInt32(bytes[start + i]) }
            for i in 16..<64 {
                let near: UInt32 = turn(words[i - 15], 7) ^ turn(words[i - 15], 18) ^ words[i - 15] >> 3
                let far: UInt32 = turn(words[i - 2], 17) ^ turn(words[i - 2], 19) ^ words[i - 2] >> 10
                words.append(words[i - 16] &+ near &+ words[i - 7] &+ far)
            }
            var v = state
            for i in 0..<64 {
                let mixed: UInt32 = turn(v[4], 6) ^ turn(v[4], 11) ^ turn(v[4], 25)
                let choice: UInt32 = v[4] & v[5] ^ ~v[4] & v[6]
                let first: UInt32 = v[7] &+ mixed &+ choice &+ constants[i] &+ words[i]
                let majority: UInt32 = v[0] & v[1] ^ v[0] & v[2] ^ v[1] & v[2]
                let second: UInt32 = (turn(v[0], 2) ^ turn(v[0], 13) ^ turn(v[0], 22)) &+ majority
                v = [first &+ second, v[0], v[1], v[2], v[3] &+ first, v[4], v[5], v[6]]
            }
            for i in 0..<8 { state[i] = state[i] &+ v[i] }
        }
        return state.map { String(format: "%08x", $0) }.joined()
    }
}
