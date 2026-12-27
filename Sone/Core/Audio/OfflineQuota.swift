import Foundation

/// How much of the device the downloads may fill, in decimal gigabytes. A choice for this device, not a part of the
/// backup. It only stops new downloads: songs that are kept already stay when the limit is lowered.
enum OfflineQuota: Int, CaseIterable, Identifiable {
    case unlimited = 0
    case gb1 = 1, gb2 = 2, gb5 = 5, gb10 = 10, gb20 = 20, gb50 = 50, gb100 = 100

    private static let key = "downloads.limitGB"

    var id: Int { rawValue }

    /// Nil without a limit.
    var byteLimit: Int64? { self == .unlimited ? nil : Int64(rawValue) * 1_000_000_000 }

    /// Whether `bytes` more fit beside what is taken already.
    func fits(_ bytes: Int64, beside taken: Int64) -> Bool {
        guard let byteLimit else { return true }
        return bytes <= byteLimit - taken
    }

    /// Not even a very short song fits beside `taken`.
    func isFull(beside taken: Int64) -> Bool { !fits(1, beside: taken) }

    static func stored(in defaults: UserDefaults = .standard) -> OfflineQuota {
        OfflineQuota(rawValue: defaults.integer(forKey: key)) ?? .unlimited
    }

    func save(in defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.key)
    }
}

/// A song does not fit under the limit.
struct OfflineQuotaExceeded: Error, Equatable {
    /// The stored songs leave no room for any other one.
    var isFull = false
}

/// The room that running downloads have claimed. `OfflineStorage` is an actor and owns it, so a check and the claim
/// that follows it happen without another download in between.
struct OfflineClaims {
    private var claims: [UUID: (name: String, bytes: Int64)] = [:]

    /// Throws unless `bytes` more fit beside the stored songs and the other downloads. An older run of the same song
    /// does not count, only one of the two files stays.
    func check(_ bytes: Int64, of name: String, stored: Int64, quota: OfflineQuota) throws {
        let others = claims.values.reduce(Int64(0)) { $1.name == name ? $0 : $0 + $1.bytes }
        // Claims do not count for `isFull`: a download that fails or is cancelled gives its room back.
        guard quota.fits(bytes, beside: stored + others) else {
            throw OfflineQuotaExceeded(isFull: quota.isFull(beside: stored))
        }
    }

    mutating func claim(_ bytes: Int64, of name: String, for id: UUID, stored: Int64, quota: OfflineQuota) throws {
        try check(bytes, of: name, stored: stored, quota: quota)
        claims[id] = (name, bytes)
    }

    mutating func release(_ id: UUID) {
        claims[id] = nil
    }
}
