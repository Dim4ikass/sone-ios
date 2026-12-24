import Foundation

/// Search and audio of SoundCloud through the interface of its website.
actor SoundCloud {
    static let shared = SoundCloud()

    static let api = "https://api-v2.soundcloud.com"
    /// More numbers in one request are refused.
    private static let pageSize = 50
    /// Names the website, not a person. It is part of the start page.
    private var clientID: String?

    private init() {}

    // MARK: - Search

    func search(_ query: String) async throws -> [OnlineTrack] {
        let answer = try await get("/search/tracks", [("q", query), ("limit", "20")])
        return Array(answer["collection"].list.compactMap(Self.track).prefix(10))
    }

    // MARK: - Playlists

    /// A set, an album or a single track by its address.
    func playlist(_ address: String) async throws -> ImportedPlaylist {
        let answer = try await get("/resolve", [("url", address)])
        guard let title = answer["title"].string else { throw OnlineFailure.unavailable }
        if answer["kind"].string == "track" {
            return ImportedPlaylist(key: address, title: title, tracks: [Self.track(answer)].compactMap { $0 })
        }
        // "system-playlist" is a mix that SoundCloud made.
        guard answer["kind"].string?.hasSuffix("playlist") == true else { throw OnlineFailure.unavailable }

        // Only the first songs are complete, the others are just numbers.
        let entries = answer["tracks"].list
        var songs: [Int64: JSON] = [:]
        for entry in entries where entry["title"].string != nil {
            if let id = entry["id"].int { songs[id] = entry }
        }
        let ids = entries.compactMap { $0["id"].int }.prefix(PlaylistImporter.limit)
        let missing = ids.filter { songs[$0] == nil }
        let pages = stride(from: 0, to: missing.count, by: Self.pageSize).map { start in
            missing[start..<min(start + Self.pageSize, missing.count)].map(String.init).joined(separator: ",")
        }
        for page in try await pages.concurrentMap(limit: 3, { try await self.get("/tracks", [("ids", $0)]) }) {
            for entry in page.list {
                if let id = entry["id"].int { songs[id] = entry }
            }
        }
        return ImportedPlaylist(
            key: address, title: title, tracks: ids.compactMap { songs[$0].flatMap(Self.track) },
            isPartial: entries.count > PlaylistImporter.limit
        )
    }

    private static func track(_ entry: JSON) -> OnlineTrack? {
        guard let id = entry["id"].int, let title = entry["title"].string,
              let page = entry["permalink_url"].string.flatMap(URL.init(string:)),
              page.scheme == "https", page.host == "soundcloud.com",
              !formats(entry).isEmpty
        else { return nil }
        let cover = entry["artwork_url"].string ?? entry["user"]["avatar_url"].string
        return OnlineTrack(
            soundcloud: String(id),
            page: page.absoluteString,
            title: title,
            artist: entry["publisher_metadata"]["artist"].string,
            user: entry["user"]["username"].string ?? "",
            duration: (entry["duration"].double ?? 0) / 1000,
            cover: cover?.replacingOccurrences(of: "-large.", with: "-t500x500.")
        )
    }

    // MARK: - Requests

    /// The website changes its identifier now and then. A refusal leads to one look for a new one.
    func get(_ path: String, _ query: [(String, String)]) async throws -> JSON {
        if let known = clientID {
            do {
                return try await HTTP.json(HTTP.url(Self.api + path, query + [("client_id", known)]))
            } catch OnlineFailure.refused(let status) where status == 401 || status == 403 {
                if clientID == known { clientID = nil }
            }
        }
        let fresh = try await findClientID()
        clientID = fresh
        return try await HTTP.json(HTTP.url(Self.api + path, query + [("client_id", fresh)]))
    }

    private func findClientID() async throws -> String {
        func page(_ url: URL) async throws -> String {
            var request = URLRequest(url: url)
            request.setValue(HTTP.browser, forHTTPHeaderField: "User-Agent")
            return String(decoding: try await HTTP.data(request), as: UTF8.self)
        }
        let site = try await page(HTTP.url("https://soundcloud.com/", []))
        if let id = Self.clientID(in: site) { return id }
        // It used to be in one of the last scripts.
        let scripts = Self.matches(#"https://a-v2\.sndcdn\.com/assets/[0-9A-Za-z._-]+\.js"#, in: site)
        for script in scripts.reversed() {
            if let url = URL(string: script), let id = Self.clientID(in: try await page(url)) { return id }
        }
        throw OnlineFailure.unexpected
    }

    private static func clientID(in text: String) -> String? {
        let patterns = [
            #""hydratable":"apiClient","data":\{"id":"[0-9A-Za-z]{32}"#,
            #"client_?[iI]d["']?\s*[:=]\s*"[0-9A-Za-z]{32}""#
        ]
        for pattern in patterns {
            if let match = matches(pattern, in: text).first {
                return String(match.filter { $0 != "\"" }.suffix(32))
            }
        }
        return nil
    }

    private static func matches(_ pattern: String, in text: String) -> [String] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }
    }
}
