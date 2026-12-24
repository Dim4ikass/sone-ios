import Foundation

/// Finds what can follow the last track of the queue.
///
/// Deezer knows which songs fit to an artist and describes them well. YouTube knows what fits to one song and fills
/// the gaps. Only the name of the artist or the number of the video is sent.
enum AutoplayService {
    private static let count = 15
    /// Enough to notice that Deezer has nothing to offer.
    private static let minimum = 8

    /// - Parameter queue: Everything that is in the queue. None of it comes again, nor what was played lately.
    static func similar(to seed: Track, queue: [Track]) async -> [Track] {
        let library = LibraryDatabase.shared
        let hidden = (try? await library.hiddenMusic()) ?? HiddenMusic()
        let recent = (try? await library.recentSongs(limit: 100)) ?? []
        var seen = Set((queue + [seed]).map { key($0.artist ?? "", $0.title) } + recent.map { key($0.artist, $0.title) })
        var result: [OnlineTrack] = []

        func take(_ songs: [OnlineTrack]) {
            for song in songs where result.count < count && !hidden.covers(artist: song.artist, title: song.title) {
                if seen.insert(key(song.artist, song.title)).inserted { result.append(song) }
            }
        }

        take((try? await fromDeezer(seed)) ?? [])
        if result.count < minimum, !Task.isCancelled { take((try? await fromYouTube(seed)) ?? []) }
        guard !result.isEmpty, !Task.isCancelled else { return [] }
        return (try? await library.store(result)) ?? []
    }

    /// "Song (Official Video)" and "Song" are the same recording.
    private static func key(_ artist: String, _ title: String) -> String {
        "\(SongText.fold(MixText.artistKey(Credits.primary(artist) ?? artist)))\u{1F}\(SongText.bareTitle(title))"
    }

    private static func fromDeezer(_ seed: Track) async throws -> [OnlineTrack] {
        guard let name = seed.artist.flatMap(Credits.primary), let artist = try await Deezer.artist(name, id: nil) else { return [] }
        return try await Deezer.radio(artist.id, limit: 40).map(\.track)
    }

    private static func fromYouTube(_ seed: Track) async throws -> [OnlineTrack] {
        guard let id = try await video(of: seed) else { return [] }
        return try await YouTube.shared.mix(of: id)
    }

    private static func video(of track: Track) async throws -> String? {
        if case .online(let song) = track.source {
            if song.site == .youtube { return song.id }
            if let page = try await LibraryDatabase.shared.resolvedPage(of: track.id).flatMap(URLComponents.init(string:)),
               let id = page.queryItems?.first(where: { $0.name == "v" })?.value { return id }
        }
        let query = [track.artist, track.title].compactMap { $0 }.joined(separator: " ")
        return try await YouTube.shared.search(query).first?.id
    }
}

extension LibraryDatabase {
    /// The songs that were played last, newest first.
    func recentSongs(limit: Int) throws -> [(artist: String, title: String)] {
        try open().rows("""
        SELECT t.artist,t.title FROM play_history h JOIN tracks t ON t.id=h.track_id ORDER BY h.started_at DESC,h.id DESC LIMIT ?
        """, [String(limit)]).map { ($0["artist"] ?? "", $0["title"] ?? "") }
    }
}
