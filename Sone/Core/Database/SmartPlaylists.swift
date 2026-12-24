import Foundation

/// Playlists that nobody fills: they are computed from the history and from the times songs were added.
enum SmartPlaylist: String, CaseIterable, Identifiable {
    case top, recent, forgotten
    var id: String { rawValue }
}

extension LibraryDatabase {
    private static let smartLimit = 100
    private static let month: Int64 = 30 * 24 * 60 * 60
    /// From this number of plays on, a song counts as one that was listened to often.
    private static let oftenPlayed = 3

    /// IDs of the songs, best first.
    func songs(of list: SmartPlaylist, now: Date = Date()) throws -> [String] {
        let monthAgo = String(Int64(now.timeIntervalSince1970) - Self.month)
        let rows: [SQLRow]
        switch list {
        case .top:
            rows = try open().rows("""
            SELECT t.id FROM play_history h JOIN tracks t ON t.id=h.track_id WHERE h.started_at>=CAST(? AS INTEGER)
            GROUP BY t.id ORDER BY count(*) DESC,total(h.listened_sec) DESC,t.id LIMIT \(Self.smartLimit)
            """, [monthAgo])
        case .recent:
            // A song from the internet that was only played has not been added by anybody.
            rows = try open().rows("""
            SELECT t.id,max(
                CASE WHEN t.source='local' OR t.cached_path GLOB 'offline:*' THEN t.added_at*1000 ELSE 0 END,
                coalesce(f.added_at,0),coalesce(p.added_at,0)) AS at
            FROM tracks t LEFT JOIN favorites f ON f.track_id=t.id
            LEFT JOIN (SELECT track_id,max(added_at) AS added_at FROM playlist_tracks GROUP BY track_id) p ON p.track_id=t.id
            WHERE at>0 ORDER BY at DESC,t.id DESC LIMIT \(Self.smartLimit)
            """)
        case .forgotten:
            rows = try open().rows("""
            SELECT t.id FROM play_history h JOIN tracks t ON t.id=h.track_id
            GROUP BY t.id HAVING count(*)>=\(Self.oftenPlayed) AND max(h.started_at)<CAST(? AS INTEGER)
            ORDER BY count(*) DESC,max(h.started_at),t.id LIMIT \(Self.smartLimit)
            """, [monthAgo])
        }
        return rows.compactMap { $0["id"] }
    }
}
