import Foundation

/// Search and audio of SoundCloud through the interface of its website.
actor SoundCloud {
    static let shared = SoundCloud()

    private static let api = "https://api-v2.soundcloud.com"
    /// More numbers in one request are refused.
    private static let pageSize = 50
    /// Names the website, not a person. It is part of the start page.
    private var clientID: String?

    private struct Playlist {
        var initialization: URL?
        var segments: [URL]
    }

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

    private struct Format {
        let address: String
        let isSegmented: Bool
        let isMP3: Bool
    }

    /// Best first: one MP3 file, then segments. Previews of 30 seconds and protected audio are left out.
    private static func formats(_ entry: JSON) -> [Format] {
        guard entry["policy"].string != "SNIP", entry["policy"].string != "BLOCK" else { return [] }
        var found: [(rank: Int, format: Format)] = []
        for item in entry["media"]["transcodings"].list where !item["snipped"].isTrue {
            guard let address = item["url"].string, let preset = item["preset"].string else { continue }
            let isMP3 = preset.hasPrefix("mp3"), isAAC = preset.hasPrefix("aac")
            switch item["format"]["protocol"].string {
            case "progressive" where isMP3 || isAAC:
                found.append((isMP3 ? 0 : 1, Format(address: address, isSegmented: false, isMP3: isMP3)))
            case "hls" where isAAC:
                found.append((preset.contains("160") ? 2 : 3, Format(address: address, isSegmented: true, isMP3: false)))
            case "hls" where isMP3:
                found.append((4, Format(address: address, isSegmented: true, isMP3: true)))
            default:
                // "cbc-encrypted-hls" and "ctr-encrypted-hls" are protected.
                continue
            }
        }
        return found.sorted { $0.rank < $1.rank }.map(\.format)
    }

    // MARK: - Audio

    /// - Parameter track: The number of the track, or the address of its page.
    func audio(_ track: String) async throws -> RemoteAudio {
        let entry = try await entry(track)
        guard let id = entry["id"].int.map(String.init) else { throw OnlineFailure.unavailable }
        var failure: Error = OnlineFailure.unavailable
        for format in Self.formats(entry) {
            do {
                return try await audio(format, of: entry, id: id)
            } catch let error as OnlineFailure {
                failure = error
            }
        }
        throw failure
    }

    /// New links for the same segments.
    func renew(_ audio: RemoteAudio, id: String) async throws -> RemoteAudio {
        let fresh = try await self.audio(id)
        guard fresh.header == audio.header, fresh.parts.map(\.size) == audio.parts.map(\.size) else {
            throw OnlineFailure.unexpected
        }
        return fresh
    }

    private func entry(_ track: String) async throws -> JSON {
        if track.allSatisfy(\.isNumber) { return try await get("/tracks/\(track)", []) }
        guard let page = URL(string: track), page.scheme == "https", page.host == "soundcloud.com" else {
            throw OnlineFailure.unavailable
        }
        return try await get("/resolve", [("url", track)])
    }

    private func audio(_ format: Format, of entry: JSON, id: String) async throws -> RemoteAudio {
        guard format.address.hasPrefix(Self.api) else { throw OnlineFailure.unexpected }
        let token = entry["track_authorization"].string.map { [("track_authorization", $0)] } ?? []
        let answer = try await get(String(format.address.dropFirst(Self.api.count)), token)
        guard let url = answer["url"].string.flatMap(URL.init(string:)), url.scheme == "https" else {
            throw OnlineFailure.unavailable
        }
        let duration = (entry["duration"].double ?? 0) / 1000
        let fileExtension = format.isMP3 ? "mp3" : "m4a"
        guard format.isSegmented else {
            let (_, size) = try await HTTP.bytes(0..<1, of: url, headers: [:])
            return try plain([RemoteAudio.Part(url: url, size: size)], id: id, fileExtension, duration)
        }

        let playlist = try await playlist(url)
        if format.isMP3 {
            guard playlist.initialization == nil else { throw OnlineFailure.unexpected }
            // MP3 has no table, its pieces simply follow each other.
            let parts = try await playlist.segments.concurrentMap { url in
                RemoteAudio.Part(url: url, size: try await HTTP.bytes(0..<1, of: url, headers: [:]).total)
            }
            return try plain(parts, id: id, fileExtension, duration)
        }
        guard let first = playlist.initialization else { throw OnlineFailure.unexpected }
        return try await fragmented(playlist.segments, initialization: first, id: id)
    }

    private func plain(
        _ parts: [RemoteAudio.Part], id: String, _ fileExtension: String, _ duration: TimeInterval
    ) throws -> RemoteAudio {
        let audio = RemoteAudio(
            origin: .soundcloud(id: id), fileExtension: fileExtension, duration: duration, header: Data(), parts: parts
        )
        guard audio.size > 0, audio.size < RemoteAudio.sizeLimit else { throw OnlineFailure.unexpected }
        return audio
    }

    private func fragmented(_ segments: [URL], initialization: URL, id: String) async throws -> RemoteAudio {
        let start = try await HTTP.data(URLRequest(url: initialization))
        let defaults = FragmentedAudio.defaults(start)
        let found = try await segments.concurrentMap { url -> (FragmentedAudio.Fragment, Int64) in
            var length = FragmentedAudio.headLength
            while true {
                let (head, size) = try await HTTP.bytes(0..<length, of: url, headers: [:])
                var needed: Int64?
                if let fragment = try FragmentedAudio.fragment(head, at: 0, defaults: defaults, needed: &needed) {
                    return (fragment, size)
                }
                guard let longer = needed, longer > length, longer <= size else { throw OnlineFailure.unexpected }
                length = longer
            }
        }
        var fragments: [FragmentedAudio.Fragment] = []
        var parts: [RemoteAudio.Part] = []
        var total: Int64 = 0
        for (url, (fragment, size)) in zip(segments, found) {
            var fragment = fragment
            fragment.offset += total
            fragments.append(fragment)
            parts.append(RemoteAudio.Part(url: url, size: size))
            total += size
        }
        let file = try FragmentedAudio(initialization: start, fragments: fragments, mediaSize: total)
        return RemoteAudio(
            origin: .soundcloud(id: id), fileExtension: "m4a", duration: file.duration, header: file.header, parts: parts
        )
    }

    private func playlist(_ url: URL) async throws -> Playlist {
        let text = String(decoding: try await HTTP.data(URLRequest(url: url)), as: UTF8.self)
        guard text.hasPrefix("#EXTM3U") else { throw OnlineFailure.unexpected }
        var result = Playlist(segments: [])
        for line in text.split(whereSeparator: \.isNewline).map(String.init) {
            if line.hasPrefix("#EXT-X-KEY"), !line.contains("METHOD=NONE") { throw OnlineFailure.unavailable }
            if line.hasPrefix("#EXT-X-MAP") {
                guard result.initialization == nil, let start = line.range(of: "URI=\""),
                      let end = line[start.upperBound...].firstIndex(of: "\"") else { throw OnlineFailure.unexpected }
                result.initialization = URL(string: String(line[start.upperBound..<end]), relativeTo: url)?.absoluteURL
            } else if !line.hasPrefix("#") {
                guard let segment = URL(string: line, relativeTo: url)?.absoluteURL, segment.scheme == "https" else {
                    throw OnlineFailure.unexpected
                }
                result.segments.append(segment)
            }
        }
        guard (1...5000).contains(result.segments.count) else { throw OnlineFailure.unexpected }
        return result
    }

    // MARK: - Requests

    /// The website changes its identifier now and then. A refusal leads to one look for a new one.
    private func get(_ path: String, _ query: [(String, String)]) async throws -> JSON {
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
