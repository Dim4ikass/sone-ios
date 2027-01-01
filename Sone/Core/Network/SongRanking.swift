import Foundation

/// What makes two results the same recording.
struct SongPrint {
    private let title: String
    private let artist: [String]
    private let duration: TimeInterval

    init(artist: String, title: String, duration: TimeInterval) {
        self.title = SongText.bareTitle(title)
        self.artist = SongText.words(Credits.primary(artist) ?? "")
        self.duration = duration
    }

    fileprivate init(searchTitle: String, artist: [String], duration: TimeInterval) {
        self.title = searchTitle
        self.artist = artist
        self.duration = duration
    }

    func matches(_ other: SongPrint, strictArtist: Bool = false) -> Bool {
        guard title == other.title else { return false }
        guard duration <= 0 || other.duration <= 0 || abs(duration - other.duration) <= 10 else { return false }
        if strictArtist { return !artist.isEmpty && artist == other.artist }
        // "MACAN" and the channel "MACAN Official" are one artist.
        func isWithin(_ part: [String], _ whole: [String]) -> Bool { !part.isEmpty && part.allSatisfy(whole.contains) }
        return isWithin(artist, other.artist) || isWithin(other.artist, artist)
    }
}

enum SongRanking {
    /// Podcasts, full albums and hour-long mixes begin about here.
    private static let long: TimeInterval = 30 * 60
    private static let otherVersions: Set<String> = [
        "cover", "кавер", "karaoke", "караоке", "slowed", "sped", "nightcore",
        "reaction", "реакция", "live", "remix", "ремикс", "mix", "лаив", "концерт", "reverb",
        "spedup", "speedup", "акустика", "acoustic", "akustik", "instrumental", "unplugged", "demo",
        "extended", "edit", "remaster", "remastered", "ускоренная", "замедленная"
    ]
    private static let promo: Set<String> = ["official", "video", "audio", "lyric", "lyrics", "music", "visualizer", "hd", "hq"]

    // Keep named versions even when promotional text shares the same brackets.
    static func searchPrint(artist: String, title: String, duration: TimeInterval) -> SongPrint {
        var name = SongText.words(Credits.primary(artist) ?? "")
        while name.count > 1, let last = name.last, ["official", "topic", "vevo"].contains(last) { name.removeLast() }
        let words = SongText.words(title)
        let version = words.contains(where: otherVersions.contains)
            ? words.filter { !promo.contains($0) }.joined(separator: " ") : SongText.bareTitle(title)
        return SongPrint(searchTitle: version, artist: name, duration: duration)
    }

    /// Best first, every recording once.
    /// - Parameters:
    ///   - lists: The answers of the sites, each in its own order.
    ///   - known: Library songs that are shown anyway.
    ///   - matching: Number of library songs that fit the query well.
    static func rank(_ lists: [[OnlineTrack]], query: [String], known: [SongPrint], matching: Int) -> [OnlineTrack] {
        struct Entry {
            let isLong: Bool
            let score: [Int]
            let track: OnlineTrack
        }
        // Whoever looks for a podcast or a mix wants the long ones.
        let wantsLong = [
            "podcast", "подкаст", "mix", "микс", "set", "album", "альбом", "сборник", "compilation", "hour", "hours",
            "часа", "часов", "audiobook", "аудиокнига"
        ].contains(where: query.contains)

        var entries: [Entry] = []
        for (site, tracks) in lists.enumerated() {
            for (place, track) in tracks.enumerated() {
                let title = SongText.words(track.title)
                let words = SongText.words(track.artist) + title
                let missing = query.filter { !words.contains($0) }.count
                let isOther = title.contains { otherVersions.contains($0) && !query.contains($0) }
                let exact = title == query || words == query
                let isLong = !wantsLong && track.duration >= long
                entries.append(Entry(
                    isLong: isLong,
                    score: [isLong ? 1 : 0, missing, isOther ? 1 : 0, exact ? 0 : 1, place, site],
                    track: track
                ))
            }
        }
        entries.sort { $0.score.lexicographicallyPrecedes($1.score) }

        let hidesLong = matching + entries.filter { !$0.isLong }.count >= 5
        var prints = known
        var result: [OnlineTrack] = []
        for entry in entries where !(entry.isLong && hidesLong) {
            let print = searchPrint(artist: entry.track.artist, title: entry.track.title, duration: entry.track.duration)
            guard !prints.contains(where: { $0.matches(print, strictArtist: true) }) else { continue }
            prints.append(print)
            result.append(entry.track)
        }
        return result
    }

    /// Uploads that can be the recording `title` by `artist`, the most likely first.
    static func candidates(
        _ tracks: [OnlineTrack], artist: String, title: String, duration: TimeInterval, tolerance: TimeInterval = tolerance
    ) -> [OnlineTrack] {
        let title = SongText.split(title.lowercased())
        let artist = SongText.split((artist.components(separatedBy: ",").first ?? artist).lowercased())
        let scored = tracks.compactMap { track -> (score: [Int], track: OnlineTrack)? in
            let difference = abs(track.duration - duration)
            guard duration <= 0 || (track.duration > 0 && difference <= tolerance) else { return nil }
            let words = SongText.split("\(track.artist) \(track.title)".lowercased())
            let text = words.joined(separator: " ")
            let missing = (title + artist).filter { !text.contains($0) }.count
            let isOther = ["cover", "remix", "slowed", "sped", "live", "karaoke"].contains {
                words.contains($0) && !title.contains($0)
            }
            let score = [missing, isOther ? 1 : 0, duration > 0 ? Int((difference * 10).rounded()) : 0]
            // Anybody uploads anything to SoundCloud, so everything has to fit there.
            guard track.site != .soundcloud || (missing == 0 && !isOther && score[2] <= 60) else { return nil }
            return (score, track)
        }
        return scored.enumerated()
            .sorted { ($0.element.score + [$0.offset]).lexicographicallyPrecedes($1.element.score + [$1.offset]) }
            .map(\.element.track)
    }

    /// Difference in length up to which two files are the same recording.
    static let tolerance: TimeInterval = 15
}
