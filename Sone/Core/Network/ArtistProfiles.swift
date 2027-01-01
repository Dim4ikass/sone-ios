import UIKit

/// The player, radio shelves and both artist pages share lookups. Keep small metadata
/// here only. CoverView already shares decoded images and limits their memory usage.
actor ArtistProfiles {
    static let shared = ArtistProfiles()

    enum Text: Equatable {
        case biography(Biography)
        case missing
        case failed
    }

    private let portraits = RemoteCovers.Pending<Result<DeezerArtist?, Error>>()
    private let articles = RemoteCovers.Pending<Result<Biography?, Error>>()
    private var artists: [String: DeezerArtist?] = [:]
    private var texts: [String: Text] = [:]
    private init() {}

    private func key(_ name: String, _ id: Int64?) -> String {
        id.map { "id:\($0)" } ?? "name:\(Credits.key(name))"
    }

    func cachedArtist(named name: String, id: Int64? = nil) -> DeezerArtist? {
        let lookup = key(name, id)
        if let artist = artists[lookup] { return artist }
        guard let artist = ProfileDisk<DeezerArtist>.read(lookup),
              id == nil || artist.id == id, Self.cacheable(artist) else { return nil }
        keep(artist, for: lookup)
        if id == nil { keep(artist, for: key(name, artist.id)) }
        return artist
    }

    private static func cacheable(_ artist: DeezerArtist) -> Bool {
        guard let cover = artist.cover else { return true }
        return CoverAddress.alternate(cover) != nil && URL(string: cover)?.path.hasPrefix("/images/artist/") == true
    }

    private static func cacheable(_ bio: Biography) -> Bool {
        guard let page = bio.page, let parts = URLComponents(string: page.absoluteString),
              let host = parts.host, ["en.wikipedia.org", "de.wikipedia.org", "ru.wikipedia.org"].contains(host)
        else { return false }
        return parts.scheme == "https" && parts.path.hasPrefix("/wiki/") && parts.user == nil &&
            parts.password == nil && parts.port == nil && parts.query == nil && parts.fragment == nil
    }

    /// Only a visible radio card requests this. Prefer cached art, then resolve a stale
    /// subscription once. A transient lookup or image failure must not strand the monogram.
    nonisolated func portrait(_ link: ArtistLink, saved: String?) async -> UIImage? {
        let cached = await cachedArtist(named: link.name, id: link.deezerID)
        let known = cached?.cover ?? saved
        if let known, let hit = await Track.picture(known, seed: link.name).localArtwork(.card) {
            return hit
        }
        return await RequestLimiter.$isBulk.withValue(true) {
            for delay in [120, 4_000, 20_000] {
                do { try await Task.sleep(for: .milliseconds(delay)) } catch { return nil }
                guard NetworkStatus.shared.isOnline else { continue }
                if delay == 120, let known {
                    if let image = await Track.picture(known, seed: link.name).loadArtwork(.card) { return image }
                    if cached?.cover != nil { continue }
                }
                do {
                    let profile = try await self.artist(named: link.name, id: link.deezerID)
                    guard let url = profile?.cover ?? known, !Task.isCancelled else { return nil }
                    if delay == 120, url == known { continue }
                    if let image = await Track.picture(url, seed: link.name).loadArtwork(.card) { return image }
                } catch is CancellationError { return nil }
                catch { continue }
            }
            return nil
        }
    }

    func artist(named name: String, id: Int64? = nil) async throws -> DeezerArtist? {
        try Task.checkCancellation()
        let lookup = key(name, id)
        if let result = artists[lookup] { return result }
        if let saved = cachedArtist(named: name, id: id) { return saved }
        let answer = await portraits.load(lookup) {
            await Result {
                let artist = try await Deezer.artist(name, id: id)
                guard let artist, id == nil || artist.id == id else { return nil }
                if Self.cacheable(artist), !Task.isCancelled {
                    ProfileDisk.save(artist, lookup)
                    if id == nil { ProfileDisk.save(artist, "id:\(artist.id)") }
                }
                return artist
            }
        }
        try Task.checkCancellation()
        guard let answer else { throw CancellationError() }
        let found = try answer.get()
        // A successful miss is reusable too. A failed transfer must be retried.
        keep(found, for: lookup)
        if id == nil, let found { keep(found, for: key(name, found.id)) }
        return found
    }

    private func keep(_ artist: DeezerArtist?, for key: String) {
        if artists.count >= 192, artists[key] == nil, let victim = artists.keys.first { artists.removeValue(forKey: victim) }
        artists.updateValue(artist, forKey: key)
    }

    func biography(of name: String, language: String, cachedOnly: Bool = false) async -> Text {
        let key = language + "\n" + Credits.key(name)
        if let text = texts[key] { return text }
        if let bio = ProfileDisk<Biography>.read(key, biography: true), Self.cacheable(bio) {
            return keep(.biography(bio), for: key)
        }
        guard !cachedOnly else { return .missing }
        let result = await articles.load(key) {
            await Result {
                let bio = try await Wikipedia.biography(of: name, language: language)
                if let bio, Self.cacheable(bio), !Task.isCancelled { ProfileDisk.save(bio, key, biography: true) }
                return bio
            }
        }
        guard !Task.isCancelled, case .success(let biography)? = result else { return .failed }
        return keep(biography.map(Text.biography) ?? .missing, for: key)
    }

    private func keep(_ text: Text, for key: String) -> Text {
        if texts.count >= 32, texts[key] == nil, let victim = texts.keys.first { texts.removeValue(forKey: victim) }
        texts[key] = text
        return text
    }
}

/// Private cache slots bound storage without a directory walk. The full fingerprint guards collisions.
private struct ProfileDisk<Value: Codable>: Codable {
    let fingerprint: UInt64
    let saved: Date
    let value: Value

    private static func location(_ key: String, _ biography: Bool) -> (UInt64, URL) {
        let hash = key.utf8.reduce(UInt64(0xCBF2_9CE4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
        let directory = URL.cachesDirectory.appendingPathComponent("ArtistMetadata-v1", isDirectory: true)
        return (hash, directory.appendingPathComponent(biography ? "text-\(hash % 128)" : "profile-\(hash % 512)"))
    }

    static func read(_ key: String, biography: Bool = false) -> Value? {
        let (hash, file) = location(key, biography)
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe), data.count <= (biography ? 65536 : 4096),
              let entry = try? JSONDecoder().decode(Self.self, from: data), entry.fingerprint == hash else { return nil }
        let age = Date().timeIntervalSince(entry.saved)
        return age >= 0 && age < (biography ? 604800 : 3600) ? entry.value : nil
    }

    static func save(_ value: Value, _ key: String, biography: Bool = false) {
        let (hash, file) = location(key, biography)
        guard let data = try? JSONEncoder().encode(Self(fingerprint: hash, saved: Date(), value: value)),
              data.count <= (biography ? 65536 : 4096) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}

extension Subscription {
    /// Old library rows may contain an album image. Never present one as a portrait.
    var portraitURL: String? {
        guard let cover, RemoteCovers.isAllowed(cover), URL(string: cover)?.path.contains("/artist/") == true else { return nil }
        return cover
    }
}
