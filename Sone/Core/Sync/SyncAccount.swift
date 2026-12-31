import Foundation
#if canImport(Security)
import Security
#endif

/// The profile that this device is connected to. Everything except the token, which lies in `SyncKeychain`.
struct SyncAccount: Codable, Equatable, Sendable {
    var url: URL
    var profileID: String
    var name: String
    var lastSync: Date?
    /// The server does not take the token any more. Nothing is sent until the user does something about it.
    var isRevoked = false

    private static let key = "sync.account"
    private static let deviceKey = "sync.device"

    static func load(from defaults: UserDefaults) -> SyncAccount? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(SyncAccount.self, from: $0) }
    }

    static func save(_ account: SyncAccount?, to defaults: UserDefaults) {
        if defaults === UserDefaults.standard { TasteFeedback.select(account) }
        if let data = account.flatMap({ try? JSONEncoder().encode($0) }) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    /// Made once, and the same for every profile.
    static func device(in defaults: UserDefaults) -> String {
        if let id = defaults.string(forKey: deviceKey) { return id }
        let id = UUID().uuidString
        defaults.set(id, forKey: deviceKey)
        return id
    }
}

/// The token opens the whole profile. It lies in the keychain of this device and nowhere else: not in the settings, not in
/// the library, not in a backup and not in the log.
enum SyncKeychain {
    #if canImport(Security)
    private static let item: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.dim4ikass.sone.sync",
        kSecAttrAccount as String: "token"
    ]

    static var token: String? {
        var query = item
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// - Parameter token: Nil deletes it.
    /// - Returns: False when the keychain has refused.
    @discardableResult
    static func save(_ token: String?) -> Bool {
        let status = SecItemDelete(item as CFDictionary)
        guard let token else { return status == errSecSuccess || status == errSecItemNotFound }
        var entry = item
        entry[kSecValueData as String] = Data(token.utf8)
        // Music plays on while the phone is locked.
        entry[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(entry as CFDictionary, nil) == errSecSuccess
    }
    #else
    /// The tests on Windows have no keychain.
    nonisolated(unsafe) private(set) static var token: String?

    @discardableResult
    static func save(_ token: String?) -> Bool {
        self.token = token
        return true
    }
    #endif
}
