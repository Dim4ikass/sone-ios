import Foundation

extension LibraryDatabase {
    /// Only reads. A session names a playlist only if its song was queued from there, see `LibraryStore.queue`.
    func recentlyPlayedPlaylists(limit: Int) throws -> [HomeResumePlay] {
        try open().rows("""
        SELECT p.id AS id,max(h.started_at) AS heard,max(h.id) AS entry FROM play_history h
        JOIN playlists p ON p.id=h.source_playlist_id
        GROUP BY p.id ORDER BY heard DESC,entry DESC LIMIT ?
        """, [String(limit)]).compactMap { row -> HomeResumePlay? in
            guard let id = row["id"], let heard = Int(row["heard"] ?? "") else { return nil }
            return HomeResumePlay(id: id, playedAt: heard)
        }
    }
}
