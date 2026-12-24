import Foundation

extension Deezer {
    /// "Deezer Charts", the account that owns the charts of all countries.
    private static let chartAccount = 637_006_841

    /// Names in the titles "Top Germany". Everything else of the account is left out: yearly lists, lists of
    /// female artists and so on.
    private static let regions: [String: String] = [
        "Worldwide": ChartCountry.world, "Algeria": "DZ", "Argentina": "AR", "Australia": "AU", "Austria": "AT",
        "Belgium": "BE", "Bolivia": "BO", "Brazil": "BR", "Bulgaria": "BG", "Canada": "CA", "Chile": "CL",
        "Colombia": "CO", "Costa Rica": "CR", "Croatia": "HR", "Czech Republic": "CZ", "Denmark": "DK",
        "Ecuador": "EC", "Egypt": "EG", "El Salvador": "SV", "Estonia": "EE", "Finland": "FI", "France": "FR",
        "Germany": "DE", "Guatemala": "GT", "Honduras": "HN", "Hungary": "HU", "Indonesia": "ID", "Ireland": "IE",
        "Israel": "IL", "Italy": "IT", "Ivory Coast": "CI", "Jamaica": "JM", "Japan": "JP", "Jordan": "JO",
        "Kenya": "KE", "Latvia": "LV", "Lebanon": "LB", "Lithuania": "LT", "Malaysia": "MY", "Mexico": "MX",
        "Morocco": "MA", "Netherlands": "NL", "Nigeria": "NG", "Norway": "NO", "Paraguay": "PY", "Peru": "PE",
        "Philippines": "PH", "Poland": "PL", "Portugal": "PT", "Romania": "RO", "Russia": "RU", "Saudi Arabia": "SA",
        "Senegal": "SN", "Serbia": "RS", "Singapore": "SG", "Slovakia": "SK", "Slovenia": "SI", "South Africa": "ZA",
        "South Korea": "KR", "Spain": "ES", "Sweden": "SE", "Switzerland": "CH", "Thailand": "TH", "Tunisia": "TN",
        "Turkey": "TR", "UK": "GB", "USA": "US", "Ukraine": "UA", "United Arab Emirates": "AE", "Venezuela": "VE"
    ]

    static func chartCountries() async throws -> [ChartCountry] {
        var seen: Set<String> = []
        return try await rows("user/\(chartAccount)/playlists", limit: 200).compactMap(playlist).compactMap { list in
            guard list.title.hasPrefix("Top "), list.trackCount > 0, let code = regions[String(list.title.dropFirst(4))],
                  seen.insert(code).inserted else { return nil }
            return ChartCountry(code: code, playlist: list)
        }
    }

    /// - Parameter language: Deezer translates the names.
    static func genres(language: String) async throws -> [DeezerGenre] {
        try await get("genre", language: language)["data"].list.compactMap { row in
            guard let id = row["id"].int, let name = row["name"].string else { return nil }
            return DeezerGenre(id: id, name: name, cover: row["picture_medium"].string)
        }
    }

    static func trendingSongs(genre: Int64, limit: Int) async throws -> [DeezerSong] {
        try await rows("chart/\(genre)/tracks", limit: limit).compactMap { song($0, album: $0["album"]) }
    }

    static func trendingArtists(genre: Int64, limit: Int) async throws -> [DeezerArtist] {
        try await rows("chart/\(genre)/artists", limit: limit).compactMap(artist)
    }

    static func trendingPlaylists(genre: Int64, limit: Int) async throws -> [DeezerPlaylist] {
        try await rows("chart/\(genre)/playlists", limit: limit).compactMap(playlist)
    }

    static func songs(inPlaylist id: Int64, limit: Int) async throws -> [DeezerSong] {
        try await rows("playlist/\(id)/tracks", limit: limit).compactMap { song($0, album: $0["album"]) }
    }

    private static func playlist(_ row: JSON) -> DeezerPlaylist? {
        guard let id = row["id"].int, let title = row["title"].string else { return nil }
        return DeezerPlaylist(
            id: id, title: title, author: row["user"]["name"].string ?? row["creator"]["name"].string,
            cover: row["picture_medium"].string, trackCount: Int(row["nb_tracks"].int ?? 0)
        )
    }
}
