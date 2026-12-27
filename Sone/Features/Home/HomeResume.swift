import Foundation

/// One card of "continue listening" on Home.
struct HomeResumeItem: Identifiable, Equatable {
    enum Kind: Equatable {
        case playlist(String)
        case album(LibraryAlbum)
    }

    let kind: Kind
    /// Seconds since 1970.
    let playedAt: Int

    var id: String {
        switch kind {
        case .playlist(let id): return "playlist\n" + id
        case .album(let album): return "album\n" + album.id
        }
    }
}

/// A playlist that the play history names as the source of a listening session.
struct HomeResumePlay: Equatable {
    let id: String
    let playedAt: Int
}

/// The play history knows playlists, but not albums. They are written down here when their own songs are queued.
/// Only on this device: it is neither synced nor part of a backup.
enum HomeResumeLog {
    struct Entry: Codable, Equatable {
        /// `LibraryAlbum.id`.
        let album: String
        let playedAt: Int
    }

    private static let key = "home.resume.albums"

    /// Newest first.
    static func load(_ defaults: UserDefaults = .standard) -> [Entry] {
        guard let data = defaults.data(forKey: key),
              let entries = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return entries
    }

    static func record(_ album: String, at date: Date, in defaults: UserDefaults = .standard) {
        var entries = load(defaults).filter { $0.album != album }
        entries.insert(Entry(album: album, playedAt: Int(date.timeIntervalSince1970)), at: 0)
        guard let data = try? JSONEncoder().encode(Array(entries.prefix(HomeResume.limit))) else { return }
        defaults.set(data, forKey: key)
    }

    static func clear(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
    }
}

enum HomeResume {
    static let limit = 12

    /// Newest first, every list once. An album that is not in the library any more is left out.
    static func merge(
        playlists: [HomeResumePlay], log: [HomeResumeLog.Entry], albums: [LibraryAlbum]
    ) -> [HomeResumeItem] {
        let known = Dictionary(albums.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var items = playlists.map { HomeResumeItem(kind: .playlist($0.id), playedAt: $0.playedAt) }
        for entry in log {
            guard let album = known[entry.album] else { continue }
            items.append(HomeResumeItem(kind: .album(album), playedAt: entry.playedAt))
        }
        items.sort { ($1.playedAt, $0.id) < ($0.playedAt, $1.id) }
        var seen = Set<String>()
        return Array(items.filter { seen.insert($0.id).inserted }.prefix(limit))
    }

    /// True while exactly these songs are queued, none of them as a part of a playlist.
    static func isQueue(_ queue: [Track], of songs: [String]) -> Bool {
        !queue.isEmpty && queue.allSatisfy { $0.playlistID == nil } && queue.map(\.id).sorted() == songs.sorted()
    }
}
