import Foundation

/// Local taste hints. Excluding a recording remains a separate explicit action.
enum TasteFeedback {
    private static let lock = NSLock()
    private static var profile = "local"
    private static var votes: [String: Int]?
    private static var version = 0

    static var revision: Int {
        lock.lock()
        defer { lock.unlock() }
        return version
    }

    static func select(_ account: SyncAccount?) {
        let key = account.map { ($0.url.host ?? "") + "|" + $0.profileID } ?? "local"
        lock.lock()
        defer { lock.unlock() }
        if profile != key { profile = key; votes = nil; version += 1 }
    }

    private static var key: String { "taste.local.1." + profile }

    static func reset(in defaults: UserDefaults = .standard) {
        lock.lock()
        defer { lock.unlock() }
        for name in defaults.dictionaryRepresentation().keys where name.hasPrefix("taste.local.1.") {
            defaults.removeObject(forKey: name)
        }
        if defaults === UserDefaults.standard {
            votes = nil
            version += 1
        }
    }

    private static func read() -> [String: Int] {
        if let votes { return votes }
        let stored = UserDefaults.standard.data(forKey: key)
        let result = stored.flatMap { try? JSONDecoder().decode([String: Int].self, from: $0) } ?? [:]
        votes = result
        return result
    }

    static func weight(artist: String, title: String) -> Double {
        lock.lock()
        let current = read()
        lock.unlock()
        guard !current.isEmpty else { return 0 }
        let song = MixText.key(artist, title)
        if let track = current[MixIdentity.key(artist, title).stored] ?? current[song.stored] { return Double(track) }
        guard !song.artist.isEmpty else { return 0 }
        return 0.45 * Double(current[MixText.key(artist, "").stored] ?? 0)
    }

    private static func save(_ values: [String: Int]) {
        votes = values
        version += 1
        if let data = try? JSONEncoder().encode(values) { UserDefaults.standard.set(data, forKey: key) }
    }

    static func rate(artist: String, title: String, more: Bool) -> () -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let old = read()
        var updated = old
        let song = MixText.key(artist, title)
        updated[MixIdentity.key(artist, title).stored] = more ? 1 : -1
        if !song.artist.isEmpty { updated[MixText.key(artist, "").stored] = more ? 1 : -1 }
        save(updated)
        let token = version
        return {
            lock.lock()
            defer { lock.unlock() }
            guard token == version else { return false }
            save(old)
            return true
        }
    }
}
