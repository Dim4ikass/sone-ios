import Foundation

/// The chart of one country, a playlist that Deezer renews every day.
struct ChartCountry: Identifiable, Equatable {
    /// ISO 3166 code, or "001" for the whole world.
    let code: String
    let playlist: DeezerPlaylist
    var id: String { code }

    static let world = "001"

    var flag: String {
        guard code.count == 2, code.utf8.allSatisfy({ (65...90).contains($0) }) else { return "🌐" }
        return code.utf8.compactMap { UnicodeScalar(Int($0) + 127397).map(String.init) }.joined()
    }

    func name(in locale: Locale) -> String? { locale.localizedString(forRegionCode: code) }
}

struct DeezerGenre: Identifiable, Hashable {
    /// 0 stands for all genres.
    static let all: Int64 = 0

    let id: Int64
    let name: String
    let cover: String?
}

struct DeezerPlaylist: Identifiable, Hashable {
    let id: Int64
    let title: String
    let author: String?
    let cover: String?
    let trackCount: Int

    /// For `LibraryStore.importPlaylist(link:)`.
    var link: String { "https://www.deezer.com/playlist/\(id)" }
}

/// The large tiles of the search page.
enum ExploreTopic: String, CaseIterable, Identifiable {
    case charts, trends, genres, artists

    var id: String { rawValue }

    var titleKey: L10nKey {
        switch self {
        case .charts: return .charts
        case .trends: return .trends
        case .genres: return .genres
        case .artists: return .popularArtists
        }
    }
}

/// What is popular in one genre now.
struct GenreTrends {
    var songs: [Track] = []
    var artists: [DeezerArtist] = []
    var playlists: [DeezerPlaylist] = []
}

/// A playlist of the library with the number of songs that were started from it.
struct PlayedPlaylist: Identifiable, Equatable {
    let id: String
    let title: String
    let plays: Int
    let minutes: Int
    let trackCount: Int
}
