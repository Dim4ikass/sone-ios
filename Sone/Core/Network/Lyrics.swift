import Foundation

struct Lyrics: Equatable {
    /// LRC, lines with time stamps.
    var synced: String?
    var plain: String?

    var isEmpty: Bool { synced == nil && plain == nil }
}

/// Lyrics from lrclib.net.
enum LRCLIB {
    /// The text for one recording. Nil when nobody has written it down.
    static func lyrics(artist: String, title: String, album: String, duration: TimeInterval) async throws -> Lyrics? {
        var query = [("artist_name", artist), ("track_name", title)]
        if duration > 0 { query.append(("duration", String(Int(duration.rounded())))) }

        do {
            let exact = album.isEmpty ? query : query + [("album_name", album)]
            let answer = lyrics(try await HTTP.json(HTTP.url("https://lrclib.net/api/get", exact)))
            if !answer.isEmpty { return answer }
        } catch OnlineFailure.refused(404) {
            // Not known under this album or length.
        }

        // Search may return several versions and may ignore the duration.
        var best: (rank: [Double], lyrics: Lyrics)?
        for entry in try await HTTP.json(HTTP.url("https://lrclib.net/api/search", query)).list {
            let found = lyrics(entry)
            let difference = duration > 0 ? entry["duration"].double.map { abs($0 - duration) } ?? 0 : 0
            guard !found.isEmpty, difference <= 8 else { continue }
            let rank = [found.synced == nil ? 1 : 0, difference]
            if best.map({ rank.lexicographicallyPrecedes($0.rank) }) ?? true { best = (rank, found) }
        }
        return best?.lyrics
    }

    private static func lyrics(_ entry: JSON) -> Lyrics {
        Lyrics(synced: entry["syncedLyrics"].string, plain: entry["plainLyrics"].string)
    }
}

/// One line of the lyrics.
struct LyricLine: Identifiable, Equatable {
    let id: Int
    /// Nil in lyrics without time stamps.
    let time: TimeInterval?
    /// Empty for a longer pause.
    let text: String
}

enum LyricsParser {
    /// Shorter pauses between two lines are not worth an empty line.
    private static let shortestPause: TimeInterval = 6

    private static let stamp = try? NSRegularExpression(pattern: #"\[(\d+):(\d{1,2}(?:\.\d+)?)\]"#)

    /// Reads "[01:02.50] Text", also with several stamps in one line. Without any stamp the lines keep
    /// their order and have no time.
    static func lines(_ text: String) -> [LyricLine] {
        let source = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        let stamped = source.flatMap(stamps)
        guard !stamped.isEmpty else {
            guard source != [""] else { return [] }
            return source.enumerated().map {
                LyricLine(id: $0.offset, time: nil, text: $0.element.trimmingCharacters(in: .whitespaces))
            }
        }
        return tidy(stamped).enumerated().map { LyricLine(id: $0.offset, time: $0.element.time, text: $0.element.text) }
    }

    private static func stamps(_ line: String) -> [(time: TimeInterval, text: String)] {
        let whole = NSRange(line.startIndex..., in: line)
        guard let stamp, case let found = stamp.matches(in: line, range: whole), !found.isEmpty else { return [] }
        let text = stamp.stringByReplacingMatches(in: line, range: whole, withTemplate: "")
            .trimmingCharacters(in: .whitespaces)
        return found.compactMap { match in
            guard let minutes = Range(match.range(at: 1), in: line).flatMap({ Double(line[$0]) }),
                  let seconds = Range(match.range(at: 2), in: line).flatMap({ Double(line[$0]) }) else { return nil }
            return (minutes * 60 + seconds, text)
        }
    }

    /// The last line that has begun. Nil before the first one and for lyrics without times.
    static func activeLine(_ lines: [LyricLine], at time: TimeInterval) -> Int? {
        // Parser output is either entirely untimed or sorted by timestamp by tidy().
        guard lines.first?.time != nil else { return nil }
        var lower = 0
        var upper = lines.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if let stamp = lines[middle].time, stamp <= time {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower == 0 ? nil : lines[lower - 1].id
    }

    /// One entry for each moment, so exactly one line can be active. Empty entries mark silence.
    private static func tidy(_ lines: [(time: TimeInterval, text: String)]) -> [(time: TimeInterval, text: String)] {
        let sorted = lines.enumerated()
            .sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }
            .map(\.element)
        var merged: [(time: TimeInterval, text: String)] = []
        for line in sorted {
            guard let last = merged.last, line.time - last.time <= 0.01 else {
                merged.append(line)
                continue
            }
            // The second text of a moment is a translation.
            if last.text.isEmpty {
                merged[merged.count - 1].text = line.text
            } else if !line.text.isEmpty, line.text != last.text {
                merged[merged.count - 1].text += "\n" + line.text
            }
        }
        return merged.enumerated().filter { index, line in
            !line.text.isEmpty
                || (index > 0 && index + 1 < merged.count && merged[index + 1].time - line.time >= shortestPause)
        }.map(\.element)
    }
}

enum LyricsLoader {
    /// Keep timestamp matching and sorting off the player's main actor, including for cached lyrics.
    static func lines(for track: Track) async throws -> [LyricLine] {
        let lyrics = try await lyrics(for: track)
        try Task.checkCancellation()
        return LyricsParser.lines(lyrics?.synced ?? lyrics?.plain ?? "")
    }

    /// A text next to the audio file wins, then the one from the last time, then lrclib.net.
    static func lyrics(for track: Track) async throws -> Lyrics? {
        if case .file(let url) = track.source, let text = neighbor(of: url) { return Lyrics(synced: text) }
        let database = LibraryDatabase.shared
        if let known = try await database.lyrics(of: track.id) { return known }
        guard let artist = track.artist, !track.title.isEmpty else { return nil }
        let album = try await database.album(of: track.id)
        let found = try await LRCLIB.lyrics(artist: artist, title: track.title, album: album, duration: track.duration)
        if let found { try await database.save(found, of: track) }
        return found
    }

    /// "Song.lrc" beside "Song.mp3".
    private static func neighbor(of audio: URL) -> String? {
        let url = audio.deletingPathExtension().appendingPathExtension("lrc")
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 1024 * 1024,
              let text = try? String(contentsOf: url, encoding: .utf8), text.contains(where: { !$0.isWhitespace })
        else { return nil }
        return text
    }
}
