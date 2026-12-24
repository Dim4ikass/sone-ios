import Foundation

/// What the card below the player tells about an artist.
struct ArtistProfile: Equatable {
    enum Text: Equatable {
        case biography(Biography)
        /// No article in the language of the app.
        case missing
        case failed
    }

    /// Nil when Deezer does not know the name or cannot be reached.
    let artist: DeezerArtist?
    let text: Text
}

/// Asks Deezer and Wikipedia once per artist and launch. Nothing is stored.
actor ArtistProfiles {
    static let shared = ArtistProfiles()

    private var known: [String: ArtistProfile] = [:]

    private init() {}

    func profile(of name: String, language: String) async -> ArtistProfile {
        let key = language + "\n" + Credits.key(name)
        if let profile = known[key] { return profile }

        async let artist = Result { try await Deezer.artist(name, id: nil) }
        async let biography = Result { try await Wikipedia.biography(of: name, language: language) }
        let (artistAnswer, biographyAnswer) = await (artist, biography)

        let text: ArtistProfile.Text
        switch biographyAnswer {
        case .success(let biography?): text = .biography(biography)
        case .success(nil): text = .missing
        case .failure: text = .failed
        }
        let profile = ArtistProfile(artist: (try? artistAnswer.get()) ?? nil, text: text)
        // Whatever failed is tried again next time.
        if case .success = artistAnswer, text != .failed { known[key] = profile }
        return profile
    }
}
