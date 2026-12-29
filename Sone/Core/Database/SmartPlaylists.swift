import Foundation

/// Playlists computed from listening history.
enum SmartPlaylist: String, CaseIterable, Identifiable {
    case top, forgotten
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
