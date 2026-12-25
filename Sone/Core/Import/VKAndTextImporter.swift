import Foundation

/// A song that is only known by its name, before `SongMatcher` has found it somewhere.
struct SongLine: Equatable {
    let artist: String
    let title: String
    /// 0 when the list does not tell it.
    var duration: TimeInterval = 0
}

/// Reads song names out of lists: text with "Artist - Song" in every line, M3U, and public pages of VK.
enum VKAndTextImporter {
    static let sizeLimit = 4 * 1024 * 1024
    /// Every line costs at least one question to a server.
    static let limit = 2000

    // MARK: - Text

    /// Text files from Windows are often not in UTF-8.
    static func text(_ data: Data) -> String? {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) { return String(data: data, encoding: .utf16) }
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1251)
    }

    /// Every song once, in the order of the list. Lines that name no artist are left out.
    static func songs(in text: String) -> [SongLine] {
        var songs: [SongLine] = []
        var seen: Set<String> = []
        /// The line behind "#EXTINF" is the address of the same song.
        var isAddress = false

        for line in text.split(whereSeparator: \.isNewline) {
            let line = line.trimmingCharacters(in: noise)
            guard !line.isEmpty else { continue }
            let song: SongLine?
            if line.hasPrefix("#") {
                guard let info = extendedInfo(line) else { continue }
                song = info
                isAddress = true
            } else if isAddress {
                isAddress = false
                continue
            } else {
                song = self.song(in: fileName(line) ?? line)
            }
            guard let song, seen.insert(Credits.key(song.artist) + "\n" + Credits.key(song.title)).inserted else { continue }
            songs.append(song)
        }
        return songs
    }

    private static let noise = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{FEFF}\u{200B}"))
    private static let quotes = CharacterSet(charactersIn: "\"«»“”„").union(.whitespaces)

    /// "#EXTINF:215 group=\"Rock\",Artist - Song".
    private static func extendedInfo(_ line: String) -> SongLine? {
        let mark = "#EXTINF:"
        guard line.uppercased().hasPrefix(mark) else { return nil }
        let info = line.dropFirst(mark.count)
        // A comma inside of quotes belongs to an attribute.
        var isQuoted = false
        guard let comma = info.firstIndex(where: { letter in
            if letter == "\"" { isQuoted.toggle() }
            return letter == "," && !isQuoted
        }), var song = song(in: String(info[info.index(after: comma)...])) else { return nil }
        let length = info[..<comma].prefix { !$0.isWhitespace }
        song.duration = max(0, Double(length) ?? 0)
        return song
    }

    /// The name of the song in a list that has only files. Nil when the line is not a path to one.
    private static func fileName(_ line: String) -> String? {
        let types = [".mp3", ".m4a", ".flac", ".wav", ".aac", ".ogg", ".opus", ".alac", ".wma"]
        let lower = line.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") { return "" }
        guard let type = types.first(where: lower.hasSuffix) else { return nil }
        let name = line.dropLast(type.count).split { $0 == "/" || $0 == "\\" }.last.map(String.init) ?? ""
        return name.contains(" ") ? name : name.replacingOccurrences(of: "_", with: " ")
    }

    /// "12. Artist — Song (3:45)" into its parts. Nil without a dash between two names.
    static func song(in line: String) -> SongLine? {
        var line = line.trimmingCharacters(in: noise)
        var duration: TimeInterval = 0
        if let place = line.range(of: #"^(\d{1,4}[.)]|[•*·▶])\s+"#, options: .regularExpression) { line.removeSubrange(place) }
        if let place = line.range(of: #"[\s(\[|]+(\d{1,2}:)?\d{1,2}:\d{2}[)\]]?$"#, options: .regularExpression) {
            let digits = line[place].split { !$0.isNumber && $0 != ":" }.first ?? ""
            duration = digits.split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) }
            line.removeSubrange(place)
        }
        // A dash with spaces is never a part of a name, so it is looked for first.
        for dash in [" — ", " – ", " - ", " ‒ ", " ― ", "\t", "—", "–"] {
            guard let place = line.range(of: dash) else { continue }
            // Lists that were made from an Exportify file separate the artists with ";".
            let artist = line[..<place.lowerBound].split(separator: ";").map { $0.trimmingCharacters(in: quotes) }
                .filter { !$0.isEmpty }.joined(separator: ", ")
            let title = line[place.upperBound...].trimmingCharacters(in: quotes)
            guard !artist.isEmpty, !title.isEmpty else { return nil }
            return SongLine(artist: artist, title: title, duration: duration)
        }
        return nil
    }

    // MARK: - VK

    struct Page: Equatable {
        /// Nil when the page does not tell it.
        let title: String?
        let songs: [SongLine]
    }

    /// Without an account VK shows most playlists only as a wall with a login or a captcha. Neither is worked around,
    /// `blocked` tells the user to bring the list as a text instead.
    static func vk(_ list: String, hash: String?) async throws -> Page {
        let key = hash.map { "_" + $0 } ?? ""
        let access = hash.map { "&access_hash=" + $0 } ?? ""
        for address in ["https://vk.com/music/playlist/\(list)\(key)", "https://m.vk.com/audio?act=audio_playlist\(list)\(access)"] {
            var request = URLRequest(url: try HTTP.url(address, []))
            request.setValue(HTTP.browser, forHTTPHeaderField: "User-Agent")
            do {
                let data = try await HTTP.data(request)
                let page = self.page(String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1251) ?? "")
                if !page.songs.isEmpty { return page }
            } catch is OnlineFailure {
                continue
            }
        }
        throw PlaylistImportFailure.blocked
    }

    /// The songs of a page, in any of the forms that VK has used for its lists.
    static func page(_ html: String) -> Page {
        let forms = [rows, marked, embedded]
        let songs = forms.lazy.map { $0(html) }.first { !$0.isEmpty } ?? []
        let name = first(#"class="[^"]*(?:AudioPlaylistSnippet__title--main|audioPlaylist__title|audio_pl_snippet__header_title)[^"]*"[^>]*>(.*?)</"#, html)
            ?? first(#"<meta[^>]+property="og:title"[^>]+content="([^"]*)""#, html)
        var seen: Set<String> = []
        return Page(
            title: name.map(plain).flatMap { $0.isEmpty ? nil : $0 },
            songs: songs.filter { !$0.artist.isEmpty && !$0.title.isEmpty && seen.insert($0.artist + "\n" + $0.title).inserted }
        )
    }

    /// `data-audio="[id,owner,url,title,performer,duration,…]"`.
    private static func rows(_ html: String) -> [SongLine] {
        matches(#"data-audio="([^"]*)""#, html).compactMap { groups in
            guard let list = (try? JSON(Data(entities(groups[0]).utf8)))?.list, list.count > 5,
                  let title = list[3].string, let artist = list[4].string else { return nil }
            return SongLine(artist: plain(artist), title: plain(title), duration: list[5].double ?? 0)
        }
    }

    /// Names in elements with a known class. The title comes first on some pages, the artist on others.
    private static func marked(_ html: String) -> [SongLine] {
        let classes = [
            (artist: "audio_row__performers", title: "audio_row__title_inner"), (artist: "ai_artist", title: "ai_title")
        ]
        for pair in classes {
            let end = #"[^"]*"[^>]*>(.*?)</(?:div|span)>"#
            let artists = matches(#"class="[^"]*\b"# + pair.artist + #"\b"# + end, html).map { plain($0[0]) }
            let titles = matches(#"class="[^"]*\b"# + pair.title + #"\b"# + end, html).map { plain($0[0]) }
            if !titles.isEmpty, titles.count == artists.count {
                return zip(artists, titles).map { SongLine(artist: $0, title: $1) }
            }
        }
        return []
    }

    /// Answers of the API that are written into the page.
    private static func embedded(_ html: String) -> [SongLine] {
        let text = #""((?:[^"\\]|\\.)*)""#
        return matches(#""artist":"# + text + #",(?:"[a-z_]+":-?\d+,)*"title":"# + text + #"(?:,"duration":(\d+))?"#, html)
            .map { groups in
                SongLine(artist: plain(unescaped(groups[0])), title: plain(unescaped(groups[1])), duration: Double(groups[2]) ?? 0)
            }
    }

    // MARK: - HTML

    private static func first(_ pattern: String, _ text: String) -> String? { matches(pattern, text).first?[0] }

    /// The groups of every match. A group that did not take part is empty.
    private static func matches(_ pattern: String, _ text: String) -> [[String]] {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: .dotMatchesLineSeparators) else { return [] }
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
    }

    private static func unescaped(_ text: String) -> String {
        (try? JSON(Data("\"\(text)\"".utf8)))?.string ?? text
    }

    /// Without tags, entities and doubled spaces.
    private static func plain(_ html: String) -> String {
        entities(html.replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func entities(_ text: String) -> String {
        var text = text
        for groups in Set(matches("&#(x?[0-9a-fA-F]{1,6});", text).map { $0[0] }) {
            let code = groups.hasPrefix("x") ? UInt32(groups.dropFirst(), radix: 16) : UInt32(groups)
            guard let scalar = code.flatMap(Unicode.Scalar.init) else { continue }
            text = text.replacingOccurrences(of: "&#\(groups);", with: String(scalar))
        }
        for (name, letter) in [("quot", "\""), ("apos", "'"), ("lt", "<"), ("gt", ">"), ("nbsp", " "), ("amp", "&")] {
            text = text.replacingOccurrences(of: "&\(name);", with: letter)
        }
        return text
    }
}
