import Foundation

/// Compares titles and names the way the Windows version does.
enum SongText {
    /// Lower case without accents.
    static func fold(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.lowercased().unicodeScalars {
            switch scalar {
            case "\u{300}"..."\u{36F}": continue
            case "ß": result.append(contentsOf: "ss".unicodeScalars)
            default: result.append(plain[scalar] ?? scalar)
            }
        }
        return String(result)
    }

    static func words(_ text: String) -> [String] { split(fold(text)) }

    /// What a search gets: "ФОГЕЛЬ;Вектор А" and "ФОГЕЛЬ, Вектор А" become the two names with a space between them.
    static func query(_ artist: String, _ title: String) -> String {
        let names = artist.split { $0 == ";" || $0 == "," || $0.isWhitespace }
        return (names + title.split(whereSeparator: \.isWhitespace)).joined(separator: " ")
    }

    /// The words of `text`, with accents.
    static func split(_ text: String) -> [String] {
        text.unicodeScalars
            .split { !($0.properties.isAlphabetic || $0.properties.numericType != nil) }
            .map { String($0) }
    }

    /// The title without what uploads of the same recording add to it: "(Official Video)", "feat. X",
    /// "[HD]". Words that name another version, such as "remix" or "live", stay.
    static func bareTitle(_ title: String) -> String {
        var kept = ""
        var rest = Substring(title)
        while let open = rest.firstIndex(where: { "([".contains($0) }),
              let close = rest[open...].firstIndex(where: { ")]".contains($0) }) {
            let inside = words(String(rest[rest.index(after: open)..<close]))
            kept += rest[..<open]
            let isGuest = inside.first.map { ["feat", "ft", "featuring", "prod"].contains($0) } ?? false
            if !isGuest, !inside.contains(where: noise.contains) { kept += " " + inside.joined(separator: " ") }
            kept += " "
            rest = rest[rest.index(after: close)...]
        }
        var list = words(kept + rest)
        if let guest = list.firstIndex(where: { ["feat", "ft", "featuring"].contains($0) }), guest > 0 {
            list.removeSubrange(guest...)
        }
        // "Song Official Video", but not a song that is called "Video".
        while list.count > 1, let last = list.last, noise.contains(last) { list.removeLast() }
        return list.joined(separator: " ")
    }

    private static let noise: Set<String> = [
        "official", "video", "audio", "lyrics", "lyric", "clip", "клип", "премьера", "текст", "hd", "hq", "4k",
        "visualizer", "visualiser", "mv", "music", "explicit", "remaster", "remastered", "официальныи", "песни", "прод"
    ]

    private static let plain: [Unicode.Scalar: Unicode.Scalar] = {
        let groups: [(Unicode.Scalar, String)] = [
            ("a", "àáâãäåāăą"), ("c", "çćč"), ("e", "èéêëēęě"), ("i", "ìíîïīı"), ("n", "ñńň"), ("o", "òóôõöøōő"),
            ("u", "ùúûüūůű"), ("y", "ýÿ"), ("s", "śšş"), ("z", "źżž"), ("l", "ł"), ("е", "ё"), ("и", "й")
        ]
        var result: [Unicode.Scalar: Unicode.Scalar] = [:]
        for (letter, variants) in groups {
            for variant in variants.precomposedStringWithCanonicalMapping.unicodeScalars { result[variant] = letter }
        }
        return result
    }()
}

/// Finds the artists behind a credit such as "A, B feat. C".
struct Credits {
    /// Well-known names that contain a separator themselves.
    private static let whole: Set<String> = [
        "above & beyond", "angus & julia stone", "belle & sebastian", "blood, sweat & tears", "brooks & dunn",
        "chase & status", "coheed & cambria", "crosby, stills & nash", "crosby, stills, nash & young",
        "daryl hall & john oates", "dimitri vegas & like mike", "earth, wind & fire", "emerson, lake & palmer",
        "hall & oates", "ike & tina turner", "iron & wine", "matt & kim", "mumford & sons", "now, now",
        "peter, paul & mary", "peter, paul and mary", "sam & dave", "simon & garfunkel", "tyler, the creator",
        "w & w", "years & years"
    ]

    /// Names that appear on their own in the library. " & " and " x " are just as common inside the name
    /// of one band, so such a credit is split only when one of its parts is known.
    private var known: [String: String] = [:]

    /// - Parameter credits: The most common ones first, their spelling wins.
    init(_ credits: [String] = []) {
        var guests: [String] = []
        for credit in credits {
            let names = Self.guests(credit).flatMap(Self.listed)
            for name in names where Self.isWhole(name) || Self.joined(name).count <= 1 {
                if names.count == 1 {
                    // The exact tag, so that it leads to the artist in the library.
                    if known[Self.key(name)] == nil { known[Self.key(name)] = credit }
                } else {
                    guests.append(name)
                }
            }
        }
        for name in guests where known[Self.key(name)] == nil { known[Self.key(name)] = name }
    }

    /// Identity of one artist name: no case and no extra spaces.
    static func key(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    /// The first artist of a credit, without a look into the library.
    static func primary(_ credit: String) -> String? { Credits().split(credit).first }

    /// Every artist once, in the order of the credit and in the spelling of the library.
    func split(_ credit: String) -> [String] {
        var names: [String] = []
        for name in Self.guests(credit).flatMap(Self.listed) {
            let parts = Self.joined(name)
            let isSeparate = parts.count > 1 && !Self.isWhole(name)
                && !parts.dropFirst().contains { Self.key($0).hasPrefix("the ") }
                && parts.contains { known[Self.key($0)] != nil }
            for part in isSeparate ? parts : [name] {
                let part = known[Self.key(part)] ?? part
                if !names.contains(where: { Self.key($0) == Self.key(part) }) { names.append(part) }
            }
        }
        return names
    }

    private static func isWhole(_ name: String) -> Bool { whole.contains(name.lowercased()) }

    /// "A (feat. B)" into "A" and "B".
    private static func guests(_ credit: String) -> [String] {
        var parts: [[Substring]] = [[]]
        var hasBracket = false
        for word in credit.split(whereSeparator: \.isWhitespace) {
            let bare = word.drop { "([".contains($0) }
            if ["feat.", "feat", "ft.", "ft", "featuring"].contains(bare.lowercased()), parts.contains(where: { !$0.isEmpty }) {
                hasBracket = hasBracket || bare.count < word.count
                parts.append([])
            } else {
                parts[parts.count - 1].append(word)
            }
        }
        return parts.enumerated().compactMap { index, words in
            var text = words.joined(separator: " ")
            if index > 0, hasBracket {
                while let last = text.last, ")]".contains(last) { text.removeLast() }
            }
            return text.isEmpty ? nil : text
        }
    }

    /// "A, B" into its names. A comma that belongs to a well-known name stays.
    private static func listed(_ segment: String) -> [String] {
        let tokens = segment.components(separatedBy: ", ")
        var names: [String] = []
        var start = 0
        while start < tokens.count {
            var end = tokens.count
            while end > start + 1, !isWhole(tokens[start..<end].joined(separator: ", ")) { end -= 1 }
            let name = tokens[start..<end].joined(separator: ", ").trimmingCharacters(in: CharacterSet(charactersIn: ", "))
            if !name.isEmpty { names.append(name) }
            start = end
        }
        return names
    }

    /// The parts around " & " and " x ". One part means that there is nothing to separate.
    private static func joined(_ name: String) -> [String] {
        let words = name.components(separatedBy: " ")
        var parts: [[String]] = [[]]
        for (index, word) in words.enumerated() {
            if index > 0, index + 1 < words.count, ["&", "x", "X", "×"].contains(word) {
                parts.append([])
            } else {
                parts[parts.count - 1].append(word)
            }
        }
        return parts.filter { !$0.isEmpty }.map { $0.joined(separator: " ") }
    }
}
