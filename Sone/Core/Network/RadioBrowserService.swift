import Foundation

/// A station that sends live over the internet. Favorites are stored in this form.
struct RadioStation: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let stream: URL
    /// Address of the picture. Many stations have none.
    let logo: String?
    /// Two letters, such as "DE".
    let country: String
    let codec: String
    /// In kbit/s. 0 when nobody knows.
    let bitrate: Int
    let tags: [String]

    /// "Pop · MP3 128".
    var summary: String {
        let sound = [codec, bitrate > 0 ? String(bitrate) : ""].filter { !$0.isEmpty }.joined(separator: " ")
        return [tags.first?.capitalized ?? "", sound].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// The community catalog radio-browser.info. Free and without a key. Only the words of the search are sent.
enum RadioBrowserService {
    /// The first name leads to any of the servers, the others are for the time when that one is down.
    private static let servers = ["all", "de1", "fi1"]
    private static let limit = 150
    /// Core Audio plays neither Ogg nor Opus.
    private static let codecs: Set<String> = ["MP3", "AAC", "AAC+"]

    /// The most popular stations of a country.
    /// - Parameter name: Part of the name, or empty for all.
    static func stations(in country: String, named name: String) async throws -> [RadioStation] {
        var query = [
            ("countrycode", country), ("hidebroken", "true"), ("order", "clickcount"), ("reverse", "true"),
            ("limit", String(limit))
        ]
        if !name.isEmpty { query.append(("name", name)) }

        var failure: Error = OnlineFailure.unavailable
        for server in servers {
            do {
                let url = try HTTP.url("https://\(server).api.radio-browser.info/json/stations/search", query)
                return unique(try await HTTP.json(url).list.compactMap(station))
            } catch {
                failure = error
                try Task.checkCancellation()
            }
        }
        throw failure
    }

    /// Nil when the last check of the catalog did not reach the station, or when iOS cannot play it.
    private static func station(_ row: JSON) -> RadioStation? {
        let codec = row["codec"].string?.uppercased() ?? ""
        let isPlaylist = row["hls"].int == 1
        guard row["lastcheckok"].int == 1, codecs.contains(codec) || isPlaylist,
              let id = row["stationuuid"].string, let name = row["name"].string,
              let stream = (row["url_resolved"].string ?? row["url"].string).flatMap(URL.init(string:)),
              ["http", "https"].contains(stream.scheme?.lowercased() ?? ""), stream.host != nil
        else { return nil }
        return RadioStation(
            id: id, name: name, stream: stream, logo: logo(row["favicon"].string), country: row["countrycode"].string ?? "",
            codec: codecs.contains(codec) ? codec : "", bitrate: Int(row["bitrate"].int ?? 0),
            tags: (row["tags"].string ?? "").split(separator: ",").prefix(3).map { $0.trimmingCharacters(in: .whitespaces) }
        )
    }

    /// iOS loads pictures only over HTTPS. Most servers that are listed without it have it.
    private static func logo(_ address: String?) -> String? {
        guard let address, var parts = URLComponents(string: address), let scheme = parts.scheme?.lowercased(),
              ["http", "https"].contains(scheme), parts.host != nil else { return nil }
        parts.scheme = "https"
        return parts.string
    }

    /// Popular stations are listed several times. The first entry has the most listeners.
    private static func unique(_ stations: [RadioStation]) -> [RadioStation] {
        var names: Set<String> = []
        var streams: Set<URL> = []
        return stations.filter { station in
            let isNewName = names.insert(SongText.fold(station.name)).inserted
            return streams.insert(station.stream).inserted && isNewName
        }
    }
}
