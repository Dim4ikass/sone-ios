import Foundation

/// Reads the CSV that Exportify writes for a Spotify playlist. This is the way for playlists that are
/// longer than the 100 songs Spotify shows without an account.
enum ExportifyCSV {
    enum Failure: Error {
        case tooLarge, unreadable, noSongs
    }

    static let sizeLimit = 16 * 1024 * 1024

    private static let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]

    private static let titles = ["track name"]
    private static let artists = ["artist name(s)", "artist names", "artists"]
    private static let albums = ["album name"]
    private static let durations = ["duration (ms)", "duration", "duration ms", "duration_ms"]
    private static let songs = ["track uri", "spotify uri", "spotify track uri", "track id"]

    /// Only some versions of Exportify write it.
    private static let covers = ["album image url"]

    static func tracks(_ data: Data) throws -> [OnlineTrack] {
        guard data.count <= sizeLimit else { throw Failure.tooLarge }
        // Exportify begins its files with a byte order mark. It would become a part of the first column, "Track URI".
        // Taken off as bytes, because not every version of Foundation leaves it in the text.
        var bytes = data[...]
        while bytes.starts(with: byteOrderMark) { bytes = bytes.dropFirst(byteOrderMark.count) }
        guard let text = String(data: Data(bytes), encoding: .utf8) else { throw Failure.unreadable }
        var rows = try rows(text)
        guard !rows.isEmpty else { throw Failure.noSongs }
        let header = rows.removeFirst().map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        func column(_ names: [String]) -> Int? {
            names.lazy.compactMap { header.firstIndex(of: $0) }.first
        }
        guard let title = column(titles), let artist = column(artists), let song = column(songs) else {
            throw Failure.unreadable
        }
        let album = column(albums)
        let duration = column(durations)
        let cover = column(covers)

        var seen: Set<String> = []
        let result = rows.compactMap { row -> OnlineTrack? in
            func field(_ index: Int?) -> String {
                guard let index, row.indices.contains(index) else { return "" }
                return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            // Local files and podcasts have no number that could be looked up.
            guard let id = id(field(song)), !field(title).isEmpty, seen.insert(id).inserted else { return nil }
            let length = duration.map { seconds(field($0), column: header[$0]) } ?? 0
            let image = RemoteCovers.isAllowed(field(cover)) ? CoverAddress.best(field(cover)) : nil
            return OnlineTrack(
                site: .spotify, id: id, page: "https://open.spotify.com/track/\(id)", title: field(title),
                artist: names(field(artist)), album: field(album), duration: length, cover: image,
                hasGenericCover: image == nil
            )
        }
        guard !result.isEmpty else { throw Failure.noSongs }
        return result
    }

    private static func id(_ value: String) -> String? {
        var id = Substring(value)
        for prefix in ["spotify:track:", "https://open.spotify.com/track/"] where id.hasPrefix(prefix) {
            id = id.dropFirst(prefix.count)
        }
        let bare = id.prefix { $0 != "?" }
        return PlaylistLink.isSpotifyID(String(bare)) ? String(bare) : nil
    }

    /// Exportify separates artists with ";", the library with ", ".
    private static func names(_ value: String) -> String {
        value.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    /// "3:25", milliseconds, or seconds when the column does not name a unit.
    private static func seconds(_ value: String, column: String) -> TimeInterval {
        let duration: TimeInterval
        if value.contains(":") {
            let parts = value.split(separator: ":", omittingEmptySubsequences: false).map { Double($0) }
            let numbers = parts.compactMap { $0 }.filter { $0.isFinite && $0 >= 0 }
            guard numbers.count == parts.count else { return 0 }
            duration = numbers.reduce(0) { $0 * 60 + $1 }
        } else {
            guard let number = Double(value), number.isFinite, number >= 0 else { return 0 }
            duration = column == "duration" && number < 10_000 ? number : number / 1000
        }
        // Keep the song even if its duration cannot be represented in milliseconds.
        return duration * 1000 < Double(Int64.max) ? duration : 0
    }

    /// RFC 4180: quoted fields may contain commas, line breaks and doubled quotes.
    private static func rows(_ text: String) throws -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = String.UnicodeScalarView()
        var isQuoted = false
        /// The field had quotes, so that `""` counts as a field too.
        var hadQuotes = false
        let scalars = Array(text.unicodeScalars)

        func endField() {
            row.append(String(field))
            field = String.UnicodeScalarView()
            hadQuotes = false
        }
        func endRow() {
            endField()
            if row.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) { rows.append(row) }
            row = []
        }

        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            index += 1
            if isQuoted {
                if scalar != "\"" {
                    field.append(scalar)
                } else if index < scalars.count, scalars[index] == "\"" {
                    field.append(scalar)
                    index += 1
                } else {
                    isQuoted = false
                }
                continue
            }
            switch scalar {
            case "\"" where field.isEmpty && !hadQuotes:
                isQuoted = true
                hadQuotes = true
            case ",":
                endField()
            case "\r":
                if index < scalars.count, scalars[index] == "\n" { index += 1 }
                endRow()
            case "\n":
                endRow()
            default:
                field.append(scalar)
            }
        }
        guard !isQuoted else { throw Failure.unreadable }
        if !field.isEmpty || !row.isEmpty { endRow() }
        return rows
    }
}
