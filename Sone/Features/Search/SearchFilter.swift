import Foundation
import SwiftUI

/// Which part of the results is shown. Only chooses from what was found, nobody is asked again.
enum SearchFilter: CaseIterable, Identifiable {
    case all, tracks, artists, albums, playlists
    case youtube, soundcloud, deezer, library

    var site: OnlineSite? {
        switch self {
        case .youtube: return .youtube
        case .soundcloud: return .soundcloud
        case .deezer: return .deezer
        default: return nil
        }
    }

    var choices: [Self] {
        var row: [Self] = [.all, .youtube, .soundcloud, .deezer, .library]
        if !row.contains(self) { row.insert(self, at: 1) }
        return row
    }

    var showsLibrary: Bool { self == .library || shows(.tracks) }
    var showsOnline: Bool { site != nil || shows(.tracks) }

    var id: Self { self }

    var titleKey: L10nKey {
        switch self {
        case .all: return .filterAll
        case .youtube: return .searchYouTube
        case .soundcloud: return .searchSoundCloud
        case .deezer: return .searchDeezer
        case .library: return .library
        case .tracks: return .filterTracks
        case .artists: return .categoryArtists
        case .albums: return .categoryAlbums
        case .playlists: return .playlists
        }
    }

    /// Between all the others a part shows only its beginning.
    static let preview = 3

    /// Albums and playlists are found in the library alone, so nothing has to be waited for.
    var asksSites: Bool { self != .albums && self != .playlists && self != .library }

    func shows(_ part: SearchFilter) -> Bool { self == .all || self == part }

    /// What can be seen of a part.
    func visible<Item>(_ items: [Item], of part: SearchFilter) -> [Item] {
        guard shows(part) else { return [] }
        return self == .all ? Array(items.prefix(Self.preview)) : items
    }
}

/// An artist of the library, or one who only sings a song that was found on the internet.
struct FoundArtist: Identifiable {
    let id: String
    let name: String
    /// Songs of the library.
    var trackIDs: [String] = []
    /// Lends its cover when the library has none.
    var track: Track?
}

/// Artists and albums of the library with their names prepared, so that every letter gets its answer at once.
struct SearchIndex {
    private struct Entry<Item> {
        let item: Item
        let line: String

        init(_ item: Item, _ names: String) {
            self.item = item
            line = SearchIndex.line(names)
        }
    }

    private let artists: [Entry<LibraryArtist>]
    private let albums: [Entry<LibraryAlbum>]
    /// Songs of the library by artist.
    private let songs: [String: [String]]

    private static let artistLimit = 40

    init(artists: [LibraryArtist] = [], albums: [LibraryAlbum] = []) {
        self.artists = artists.map { Entry($0, $0.name) }
        self.albums = albums.map { Entry($0, "\($0.artist) \($0.title)") }
        songs = Dictionary(artists.map { ($0.id, $0.trackIDs) }) { first, _ in first }
    }

    /// Names that contain the query, the exact one first, then who sings the songs that were found.
    /// - Parameter namesOnly: Without the last ones.
    func artists(_ query: String, among tracks: [Track], namesOnly: Bool) -> [FoundArtist] {
        let words = SongText.words(query)
        guard !words.isEmpty else { return [] }
        let whole = words.joined(separator: " ")
        let own = artists.filter { Self.fits(words, $0.line) }
        var found = (own.filter { $0.line == whole } + own.filter { $0.line != whole }).map {
            FoundArtist(id: $0.item.id, name: $0.item.name, trackIDs: $0.item.trackIDs)
        }
        var known = Set(found.map(\.id))
        var others: [FoundArtist] = []
        for track in tracks {
            guard let name = track.artist.flatMap(Credits.primary) else { continue }
            let key = Credits.key(name)
            guard known.insert(key).inserted else { continue }
            let artist = FoundArtist(id: key, name: name, trackIDs: songs[key] ?? [], track: track)
            if Self.fits(words, Self.line(name)) { found.append(artist) } else if !namesOnly { others.append(artist) }
        }
        return Array((found + others).prefix(Self.artistLimit))
    }

    func albums(_ query: String) -> [LibraryAlbum] {
        let words = SongText.words(query)
        return words.isEmpty ? [] : albums.filter { Self.fits(words, $0.line) }.map(\.item)
    }

    static func playlists(_ query: String, in lists: [LibraryPlaylist]) -> [LibraryPlaylist] {
        let words = SongText.words(query)
        return words.isEmpty ? [] : lists.filter { fits(words, line($0.title)) }
    }

    private static func line(_ text: String) -> String { SongText.words(text).joined(separator: " ") }

    private static func fits(_ words: [String], _ line: String) -> Bool { words.allSatisfy(line.contains) }
}

/// The filters side by side, in the shape of the current design.
struct SearchFilterChips: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    @Binding var selection: SearchFilter

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(selection.choices) { chip($0) }
            }
        }
        .sharpShelf()
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func chip(_ filter: SearchFilter) -> some View {
        let isOn = filter == selection
        return Button { withAnimation(Motion.snappy) { selection = filter } } label: {
            Text(localization[filter.titleKey])
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isOn ? theme.onAccent(for: colorScheme) : Color.primary)
                .padding(.horizontal, 16)
                .frame(minHeight: 36)
                .background(theme.accent(for: colorScheme).opacity(isOn ? 1 : 0), in: ControlShape())
                .insetSurface(in: ControlShape())
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Only used for explicit external navigation. Never queried by OnlineSearch.
enum ExternalSearch: String, CaseIterable {
    case spotify = "https://open.spotify.com/search/"
    case apple = "https://music.apple.com/search?term="
    case yandex = "https://music.yandex.ru/search?text="
    case amazon = "https://music.amazon.com/search/"

    @MainActor func title(_ localization: LocalizationManager) -> String {
        switch self {
        case .spotify: return localization[.searchSpotify]
        case .apple: return localization[.searchAppleMusic]
        case .yandex: return localization[.searchYandex]
        case .amazon: return "Amazon Music"
        }
    }

    static func term(_ query: String) -> String? {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.utf8.count <= 1024, !text.contains("://"), !SongText.words(text).isEmpty, !PlaylistLink.isLink(text) else { return nil }
        return text.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn:
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_~"))
    }
}

struct ExternalSearchMenu: View {
    @EnvironmentObject private var localization: LocalizationManager
    let query: String

    var body: some View {
        if let term = ExternalSearch.term(query) {
            Menu {
                ForEach(ExternalSearch.allCases, id: \.self) { site in
                    if let url = URL(string: site.rawValue + term) {
                        Link(destination: url) { Text(site.title(localization)) }
                    }
                }
            } label: {
                Label(localization[.searchExternally], systemImage: "arrow.up.right.square")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(minHeight: Metrics.touchTarget)
            }
        }
    }
}
