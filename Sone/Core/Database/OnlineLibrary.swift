import Foundation

/// Only used for a search that returned no literal local match. One word
/// may have one missing, additional, replaced or transposed character.
enum LocalSpelling {
    static func matches(_ query: [String], words: [String]) -> Bool {
        var correction = false
        for token in query where !words.contains(where: { $0.contains(token) }) {
            guard !correction, (4...32).contains(token.count),
                  token.contains(where: \.isLetter), words.contains(where: { close(token, $0) }) else { return false }
            correction = true
        }
        return correction
    }

    private static func close(_ token: String, _ word: String) -> Bool {
        let a = token.count, b = word.count
        guard abs(a - b) <= 1 else { return false }
        var first = token[...], second = word[...]
        while let letter = first.first, letter == second.first {
            first = first.dropFirst()
            second = second.dropFirst()
        }
        if a != b { return a > b ? first.dropFirst() == second : first == second.dropFirst() }
        if first.dropFirst() == second.dropFirst() { return true }
        return first.first == second.dropFirst().first && second.first == first.dropFirst().first &&
            first.dropFirst(2) == second.dropFirst(2)
    }
}

/// Songs from the internet live in the same table as the files. `preview=1` marks those that were only
/// found: they are not part of the library until somebody plays or likes them.
extension LibraryDatabase {
    /// Everything that `track(_:)` needs, from `tracks t`. The picture of a playlist is not the cover of its songs.
    static let trackColumns = """
    t.id,t.source,t.external_id,t.source_url,t.title,t.artist,t.duration_sec,t.file_path,t.cover_path,
      CASE WHEN t.generic_cover=1 THEN NULL ELSE t.cover_url END AS cover_url,t.preview,
      EXISTS(SELECT 1 FROM folder_tracks f JOIN library_folders l ON l.id=f.folder_id
        WHERE l.path='ios:Documents' AND f.track_id=t.id) AS present
    """

    /// Nil for a file that exists only on the computer of a backup.
    static func track(_ row: SQLRow) -> Track? {
        guard let id = row["id"], let title = row["title"],
              let duration = Double(row["duration_sec"] ?? ""), duration.isFinite, duration >= 0
        else { return nil }
        let source: Track.Source
        if let site = OnlineSite(rawValue: row["source"] ?? "") {
            guard let external = row["external_id"], !external.isEmpty else { return nil }
            source = .online(OnlineReference(site: site, id: external))
        } else {
            guard row["present"] == "1", duration > 0,
                  let url = row["file_path"].flatMap(LocalLibraryScanner.url) else { return nil }
            source = .file(url)
        }
        let artist = row["artist"] ?? ""
        return Track(
            id: id, source: source, title: title, artist: artist.isEmpty ? nil : artist, duration: duration,
            coverName: row["cover_path"], coverURL: row["cover_url"]
        )
    }

    func tracks(_ ids: [String]) throws -> [Track] {
        let json = String(decoding: try JSONEncoder().encode(ids), as: UTF8.self)
        return try open().rows("""
        SELECT \(Self.trackColumns) FROM json_each(?) j JOIN tracks t ON t.id=CAST(j.value AS INTEGER) ORDER BY j.key
        """, [json]).compactMap(Self.track)
    }

    /// Search hits share their IDs with imports, favorites and the queue, so a known row is never replaced.
    func store(_ songs: [OnlineTrack]) throws -> [Track] {
        let db = try open()
        return try tracks(db.transaction { try insert(songs, isPreview: true, into: db) })
    }

    /// Returns the IDs in the order of `songs`. Call it inside of a transaction.
    func insert(_ songs: [OnlineTrack], isPreview: Bool, into db: SQLite) throws -> [String] {
        try songs.compactMap { song in
            try db.rows("""
            INSERT INTO tracks(source,external_id,source_url,title,artist,album,duration_sec,cover_url,format,preview,generic_cover)
            VALUES(?,?,?,?,?,?,?,?,'',?,?)
            ON CONFLICT(source,external_id) DO UPDATE SET preview=min(preview,excluded.preview),
            source_url=excluded.source_url,
            cover_url=CASE WHEN generic_cover AND NOT excluded.generic_cover AND excluded.cover_url IS NOT NULL
                THEN excluded.cover_url ELSE coalesce(cover_url,excluded.cover_url) END,
            generic_cover=CASE WHEN excluded.cover_url IS NOT NULL AND (generic_cover OR cover_url IS NULL)
                THEN excluded.generic_cover ELSE generic_cover END,
            duration_sec=CASE WHEN duration_sec=0 THEN excluded.duration_sec ELSE duration_sec END
            RETURNING id
            """, [song.site.rawValue, song.id, song.page, song.title, song.artist, song.album,
                  String(song.duration), song.cover, isPreview ? "1" : "0", song.hasGenericCover ? "1" : "0"]).first?["id"]
        }
    }

    /// Found songs that nobody came back to.
    /// - Parameter queued: IDs of songs that the restored queue still holds.
    func removeUnusedPreviews(except queued: [String]) throws {
        let json = String(decoding: try JSONEncoder().encode(queued), as: UTF8.self)
        try open().rows("""
        DELETE FROM tracks WHERE preview=1 AND cached_path IS NULL
        AND NOT EXISTS(SELECT 1 FROM mix_tracks WHERE track_id=tracks.id)
        AND NOT EXISTS(SELECT 1 FROM favorites WHERE track_id=tracks.id)
        AND NOT EXISTS(SELECT 1 FROM playlist_tracks WHERE track_id=tracks.id)
        AND NOT EXISTS(SELECT 1 FROM play_history WHERE track_id=tracks.id)
        AND id NOT IN (SELECT CAST(value AS INTEGER) FROM json_each(?))
        """, [json])
    }

    // MARK: - Search

    struct LibraryHit {
        let track: Track
        let print: SongPrint
        /// 0 is an exact match, 4 fits only by album, 5 is a spelling suggestion.
        let rank: Int
    }

    /// Library songs that contain every word of the query, best first.
    func search(_ query: [String], suggest: Bool = false) throws -> [LibraryHit] {
        guard !query.isEmpty else { return [] }
        // The next letter was faster.
        try Task.checkCancellation()
        let whole = query.joined(separator: " ")
        let spelling = suggest && query.count <= 6 && query.contains { (4...40).contains($0.utf8.count) }
        // Stream the index so a new keystroke can stop SQLite before the whole
        // library is copied. Within each rank the title index is already stable.
        var index = 0, matched = false
        var buckets = Array(repeating: [LibraryHit](), count: 6)
        try open().forEachRow("""
        SELECT \(Self.trackColumns),t.album FROM tracks t
        WHERE t.preview=0 OR EXISTS(SELECT 1 FROM playlist_tracks p WHERE p.track_id=t.id)
          OR EXISTS(SELECT 1 FROM favorites f WHERE f.track_id=t.id)
        ORDER BY t.title COLLATE NOCASE,t.id
        """) { row in
            if index.isMultiple(of: 64) { try Task.checkCancellation() }
            index += 1
            let song = SongText.words(row["title"] ?? ""), names = SongText.words(row["artist"] ?? "")
            let title = song.joined(separator: " ")
            let artist = names.joined(separator: " ")
            func fits(_ text: String) -> Bool { query.allSatisfy(text.contains) }
            let rank: Int
            if [title, "\(artist) \(title)", "\(title) \(artist)"].contains(whole) {
                rank = 0
            } else if artist == whole {
                rank = 1
            } else if fits(title) {
                rank = 2
            } else if fits("\(artist) \(title)") {
                rank = 3
            } else if fits("\(artist) \(title) \(SongText.words(row["album"] ?? "").joined(separator: " "))") {
                rank = 4
            } else if spelling, !matched, buckets[5].count < 12, LocalSpelling.matches(query, words: song + names) {
                rank = 5
            } else {
                return
            }
            guard let track = Self.track(row) else { return }
            let print = SongRanking.searchPrint(artist: track.artist ?? "", title: track.title, duration: track.duration)
            buckets[rank].append(LibraryHit(track: track, print: print, rank: rank))
            if rank < 5 { matched = true }
        }
        try Task.checkCancellation()
        return matched ? buckets.prefix(5).flatMap { $0 } : buckets[5]
    }

    // MARK: - Where the audio comes from

    /// The page that delivered the audio last time.
    func resolvedPage(of id: String) throws -> String? {
        try open().rows("SELECT resolved_url FROM tracks WHERE id=?", [id]).first?["resolved_url"]
    }

    /// Another upload that took the place of a song of YouTube or SoundCloud. Windows writes the page of the song itself
    /// into the same field.
    func replacementPage(of id: String) throws -> String? {
        try open().rows("""
        SELECT resolved_url FROM tracks WHERE id=? AND source IN('youtube','soundcloud') AND resolved_url!=source_url
        """, [id]).first?["resolved_url"]
    }

    /// The same song may be known from SoundCloud already.
    func soundCloudPage(title: String, artist: String, duration: TimeInterval) throws -> String? {
        try open().rows("""
        SELECT CASE WHEN source='soundcloud' THEN source_url ELSE resolved_url END AS page FROM tracks
        WHERE title=? COLLATE NOCASE AND artist=? COLLATE NOCASE AND abs(duration_sec-?)<=3
        AND (source='soundcloud' OR resolved_url LIKE 'https://soundcloud.com/%') LIMIT 1
        """, [title, artist, String(duration)]).first?["page"]
    }

    func saveResolved(_ page: String, duration: TimeInterval, of id: String) throws {
        try open().rows("""
        UPDATE tracks SET resolved_url=?,duration_sec=CAST(? AS REAL) WHERE id=?
        """, [page, String(duration), id])
    }

    // MARK: - Lyrics

    func album(of id: String) throws -> String {
        try open().rows("SELECT album FROM tracks WHERE id=?", [id]).first?["album"] ?? ""
    }

    func lyrics(of id: String) throws -> Lyrics? {
        guard let row = try open().rows("SELECT synced_lrc,plain_text FROM lyrics_cache WHERE track_id=?", [id]).first else {
            return nil
        }
        let texts = [row["synced_lrc"], row["plain_text"]].map { text in
            text.flatMap { $0.contains { !$0.isWhitespace } ? $0 : nil }
        }
        let lyrics = Lyrics(synced: texts[0], plain: texts[1])
        return lyrics.isEmpty ? nil : lyrics
    }

    /// The tags may have changed while the server was thinking, then the text belongs to another song.
    func save(_ lyrics: Lyrics, of track: Track) throws {
        try open().rows("""
        INSERT OR REPLACE INTO lyrics_cache(track_id,synced_lrc,plain_text,source)
        SELECT id,?,?,'lrclib' FROM tracks WHERE id=? AND artist=? AND title=?
        """, [lyrics.synced, lyrics.plain, track.id, track.artist ?? "", track.title])
    }
}
