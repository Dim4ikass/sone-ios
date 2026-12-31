import Foundation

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
        artists[key(name, id)] ?? nil
    }

    func artist(named name: String, id: Int64? = nil) async throws -> DeezerArtist? {
        try Task.checkCancellation()
        let lookup = key(name, id)
        if let result = artists[lookup] { return result }
        let answer = await portraits.load(lookup) {
            await Result { try await Deezer.artist(name, id: id) }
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
        guard !cachedOnly else { return .missing }
        let result = await articles.load(key) {
            await Result { try await Wikipedia.biography(of: name, language: language) }
        }
        guard !Task.isCancelled, case .success(let biography)? = result else { return .failed }
        let text = biography.map(Text.biography) ?? .missing
        if texts.count >= 32, texts[key] == nil, let victim = texts.keys.first { texts.removeValue(forKey: victim) }
        texts[key] = text
        return text
    }
}

extension Subscription {
    /// Old library rows may contain an album image. Never present one as a portrait.
    var portraitURL: String? {
        guard let cover, RemoteCovers.isAllowed(cover), URL(string: cover)?.path.contains("/artist/") == true else { return nil }
        return cover
    }
}
