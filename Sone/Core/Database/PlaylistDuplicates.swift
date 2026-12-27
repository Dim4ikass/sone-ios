import Foundation

/// Songs that a playlist has already.
struct PlaylistDuplicates: Equatable {
    /// The very same entries. The schema allows each of them only once in a playlist.
    var same: Set<String> = []
    /// The same recording from another site, or from a file.
    var alike: Set<String> = []

    var all: Set<String> { same.union(alike) }
}

struct PlaylistMatch: Identifiable, Hashable {
    let kept: String
    let id: String
}

extension LibraryDatabase {
    private struct Song {
        let id: String
        /// Nil without an artist or a title: there is nothing to compare then.
        let print: SongPrint?
        let titleKey: String

        init?(_ row: SQLRow) {
            guard let id = row["id"] else { return nil }
            self.id = id
            let title = row["title"] ?? "", artist = row["artist"] ?? ""
            titleKey = SongText.bareTitle(title)
            let isNamed = !titleKey.isEmpty && !SongText.words(title).isEmpty && !SongText.words(artist).isEmpty
            print = isNamed ? SongPrint(artist: artist, title: title, duration: Double(row["duration_sec"] ?? "") ?? 0) : nil
        }

        func isAlike(_ other: Song) -> Bool {
            guard let print, let other = other.print else { return false }
            return print.matches(other)
        }
    }

    /// Which of `tracks` the playlist has already.
    func duplicates(of tracks: [String], inPlaylist id: String) throws -> PlaylistDuplicates {
        let json = String(decoding: try JSONEncoder().encode(tracks), as: UTF8.self)
        let wanted = try open().rows("""
        SELECT t.id,t.title,t.artist,t.duration_sec FROM json_each(?) j JOIN tracks t ON t.id=CAST(j.value AS INTEGER)
        """, [json]).compactMap(Song.init)
        let songs = try songs(inPlaylist: id)
        let known = Set(songs.map(\.id))
        var result = PlaylistDuplicates()
        for song in wanted {
            if known.contains(song.id) {
                result.same.insert(song.id)
            } else if songs.contains(where: song.isAlike) {
                result.alike.insert(song.id)
            }
        }
        return result
    }

    /// Compare only equal normalized titles. Preserve the first occurrence in playlist order.
    func playlistMatches(_ id: String) throws -> [PlaylistMatch] {
        var kept: [String: [Song]] = [:]
        var result: [PlaylistMatch] = []
        for song in try songs(inPlaylist: id) where song.print != nil {
            try Task.checkCancellation()
            if let original = kept[song.titleKey]?.first(where: song.isAlike) {
                result.append(PlaylistMatch(kept: original.id, id: song.id))
            } else {
                kept[song.titleKey, default: []].append(song)
            }
        }
        return result
    }

    /// Reject stale choices if sync or reordering changed the original between preview and confirmation.
    func removeReviewed(_ selected: Set<PlaylistMatch>, fromPlaylist id: String) throws -> Bool {
        guard !selected.isEmpty, selected.isSubset(of: Set(try playlistMatches(id))) else { return false }
        try remove(Set(selected.map(\.id)), fromPlaylist: id)
        return true
    }

    private func songs(inPlaylist id: String) throws -> [Song] {
        try open().rows("""
        SELECT t.id,t.title,t.artist,t.duration_sec FROM playlist_tracks p JOIN tracks t ON t.id=p.track_id
        WHERE p.playlist_id=? ORDER BY p.position
        """, [id]).compactMap(Song.init)
    }
}
