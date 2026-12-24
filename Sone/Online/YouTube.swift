import Foundation

/// Search and audio of YouTube through InnerTube, the interface of YouTube's own apps.
///
/// Only format 140 is used: AAC in M4A. Core Audio cannot open the others (Opus in WebM).
actor YouTube {
    static let shared = YouTube()

    /// An app of YouTube. Which of them get working links changes every few months, so there are several.
    struct Client {
        let name: String
        let version: String
        let userAgent: String
        let device: [String: Any]
    }

    static let clients: [Client] = [
        Client(
            name: "IOS_PRODUCER",
            version: "0.147.945",
            userAgent: "com.google.ios.youtubeproducer/0.147.945 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
            device: ["deviceMake": "Apple", "deviceModel": "iPhone16,2", "osName": "iPhone", "osVersion": "18.3.2.22D82"]
        ),
        Client(
            name: "VISIONOS",
            version: "1.02",
            userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) "
                + "Version/26.0 Safari/605.1.15",
            device: ["deviceMake": "Apple", "deviceModel": "RealityDevice17,1", "osName": "visionOS",
                     "osVersion": "26.5.23O471"]
        ),
        Client(
            name: "ANDROID_VR",
            version: "1.65.10",
            userAgent: "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; "
                + "eureka-user Build/SQ3A.220605.009.A1) gzip",
            device: ["deviceMake": "Oculus", "deviceModel": "Quest 3", "osName": "Android", "osVersion": "12L",
                     "androidSdkVersion": 32]
        ),
        Client(
            name: "IOS",
            version: "21.02.3",
            userAgent: "com.google.ios.youtube/21.02.3 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
            device: ["deviceMake": "Apple", "deviceModel": "iPhone16,2", "osName": "iPhone", "osVersion": "18.3.2.22D82"]
        )
    ]

    private static let web = Client(name: "WEB", version: "2.20250515.01.00", userAgent: HTTP.browser, device: [:])
    /// Asks for videos only.
    private static let videosOnly = "EgIQAQ%3D%3D"

    private struct Link {
        let url: URL
        let size: Int64
        let initialization: Range<Int64>
        let index: Range<Int64>
    }

    /// Anonymous identity that YouTube expects with every request. Lives only in memory.
    private var visitor: (id: String, date: Date)?

    private init() {}

    // MARK: - Search

    func search(_ query: String) async throws -> [OnlineTrack] {
        let answer = try await post("search", ["query": query, "params": Self.videosOnly], as: Self.web)
        if let id = answer["responseContext"]["visitorData"].string { visitor = (id, Date()) }
        let sections = answer["contents"]["twoColumnSearchResultsRenderer"]["primaryContents"]["sectionListRenderer"]["contents"]
        let videos = sections.list
            .flatMap { $0["itemSectionRenderer"]["contents"].list }
            .map { $0["videoRenderer"] }
        return Array(videos.compactMap(Self.track).prefix(10))
    }

    private static func track(_ video: JSON) -> OnlineTrack? {
        guard let id = video["videoId"].string, isID(id),
              // Streams that are live now have no length.
              let length = video["lengthText"]["simpleText"].string.flatMap(seconds)
        else { return nil }
        return OnlineTrack(
            youtube: id,
            title: video["title"]["runs"].list.compactMap { $0["text"].string }.joined(separator: " "),
            channel: video["ownerText"]["runs"].list.first?["text"].string ?? "",
            duration: length
        )
    }

    /// The day of the upload as YYYY-MM-DD.
    func published(_ id: String) async throws -> String? {
        let answer = try await post("player", ["videoId": id], as: Self.web)
        return answer["microformat"]["playerMicroformatRenderer"]["publishDate"].string.map { String($0.prefix(10)) }
    }

    // MARK: - Playlists

    func playlist(_ id: String, key: String) async throws -> ImportedPlaylist {
        var answer = try await post("browse", ["browseId": "VL" + id], as: Self.web)
        guard let title = answer["metadata"]["playlistMetadataRenderer"]["title"].string else { throw OnlineFailure.unavailable }
        let tabs = answer["contents"]["twoColumnBrowseResultsRenderer"]["tabs"].list
        // Behind the first section there are only suggestions.
        let section = tabs.first?["tabRenderer"]["content"]["sectionListRenderer"]["contents"].list.first
        let content = section?["itemSectionRenderer"]["contents"].list ?? []
        var rows = content.first?["playlistVideoListRenderer"]["contents"].list ?? []
        if rows.isEmpty { rows = content }

        var tracks: [OnlineTrack] = []
        var seen: Set<String> = []
        while true {
            tracks += rows.compactMap(Self.entry).filter { seen.insert($0.id).inserted }
            guard let next = rows.last.flatMap(Self.continuation) else { break }
            guard tracks.count < PlaylistImporter.limit else {
                return ImportedPlaylist(key: key, title: title, tracks: tracks, isPartial: true)
            }
            answer = try await post("browse", ["continuation": next], as: Self.web)
            rows = answer["onResponseReceivedActions"].list.flatMap { $0["appendContinuationItemsAction"]["continuationItems"].list }
        }
        return ImportedPlaylist(key: key, title: title, tracks: tracks)
    }

    /// One video as a playlist of its own.
    func single(_ id: String, key: String) async throws -> ImportedPlaylist {
        let details = try await post("player", ["videoId": id], as: Self.clients[0])["videoDetails"]
        guard details["videoId"].string == id, let title = details["title"].string,
              let length = details["lengthSeconds"].string.flatMap(TimeInterval.init), length > 0
        else { throw OnlineFailure.unavailable }
        let track = OnlineTrack(youtube: id, title: title, channel: details["author"].string ?? "", duration: length)
        return ImportedPlaylist(key: key, title: track.title, tracks: [track])
    }

    /// A row of a playlist, in the new form or in the old one. Deleted and private videos have no length.
    private static func entry(_ row: JSON) -> OnlineTrack? {
        let old = row["playlistVideoRenderer"]
        if let id = old["videoId"].string {
            guard isID(id), let length = old["lengthSeconds"].string.flatMap(TimeInterval.init) else { return nil }
            return OnlineTrack(
                youtube: id,
                title: old["title"]["runs"].list.compactMap { $0["text"].string }.joined(separator: " "),
                channel: old["shortBylineText"]["runs"].list.first?["text"].string ?? "",
                duration: length
            )
        }
        let new = row["lockupViewModel"]
        guard let id = new["contentId"].string, isID(id) else { return nil }
        let overlays = new["contentImage"]["thumbnailViewModel"]["overlays"].list
        let badges = overlays.flatMap { overlay in
            overlay["thumbnailBottomOverlayViewModel"]["badges"].list + overlay["thumbnailOverlayBadgeViewModel"]["thumbnailBadges"].list
        }
        let texts = badges.compactMap { $0["thumbnailBadgeViewModel"]["text"].string }
        let metadata = new["metadata"]["lockupMetadataViewModel"]
        let lines = metadata["metadata"]["contentMetadataViewModel"]["metadataRows"].list
        guard let title = metadata["title"]["content"].string, let length = texts.lazy.compactMap(seconds).first else { return nil }
        return OnlineTrack(
            youtube: id, title: title,
            channel: lines.first?["metadataParts"].list.first?["text"]["content"].string ?? "", duration: length
        )
    }

    /// The key to the next hundred rows.
    private static func continuation(_ row: JSON) -> String? {
        row["continuationItemViewModel"]["continuationCommand"]["innertubeCommand"]["continuationCommand"]["token"].string
            ?? row["continuationItemRenderer"]["continuationEndpoint"]["continuationCommand"]["token"].string
    }

    static func isID(_ id: String) -> Bool {
        id.utf8.count == 11 && id.utf8.allSatisfy { byte in
            (48...57).contains(byte) || (65...90).contains(byte) || (97...122).contains(byte) || byte == 45 || byte == 95
        }
    }

    /// From "1:02:03".
    private static func seconds(_ text: String) -> TimeInterval? {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { Int($0) }.filter { $0 >= 0 }
        guard (2...3).contains(parts.count), numbers.count == parts.count else { return nil }
        return TimeInterval(numbers.reduce(0) { $0 * 60 + $1 })
    }

    // MARK: - Audio

    /// Asks one client after the other until the link of one works.
    func audio(_ id: String) async throws -> RemoteAudio {
        var failure: Error = OnlineFailure.unavailable
        for client in Self.clients.indices {
            do {
                return try await audio(id, client: client)
            } catch let error as OnlineFailure {
                failure = error
            }
        }
        throw failure
    }

    /// New links for the same file, from the clients after `client`.
    func renew(_ audio: RemoteAudio, id: String, after client: Int) async throws -> RemoteAudio {
        var failure: Error = OnlineFailure.unavailable
        for step in 1...Self.clients.count {
            let next = (client + step) % Self.clients.count
            do {
                let link = try await link(id, client: next)
                // Another version of the file cannot continue the one that has begun.
                guard audio.parts.count == 1, link.size == audio.parts[0].size else { throw OnlineFailure.unexpected }
                var audio = audio
                audio.origin = .youtube(id: id, client: next)
                audio.parts[0].url = link.url
                audio.requestHeaders = ["User-Agent": Self.clients[next].userAgent]
                return audio
            } catch let error as OnlineFailure {
                failure = error
            }
        }
        throw failure
    }

    private func audio(_ id: String, client: Int) async throws -> RemoteAudio {
        let link = try await link(id, client: client)
        let headers = ["User-Agent": Self.clients[client].userAgent]
        let load: @Sendable (Range<Int64>) async throws -> Data = { range in
            let (data, total) = try await HTTP.bytes(range, of: link.url, headers: headers)
            guard total == link.size else { throw OnlineFailure.unexpected }
            return data
        }

        let start = try await load(0..<link.index.upperBound)
        let initialization = start.subdata(in: Int(link.initialization.lowerBound)..<Int(link.initialization.upperBound))
        let index = start.subdata(in: Int(link.index.lowerBound)..<Int(link.index.upperBound))
        let defaults = FragmentedAudio.defaults(initialization)
        let fragments = try await FragmentedAudio.index(index, end: link.index.upperBound).concurrentMap { range in
            guard range.upperBound <= link.size else { throw OnlineFailure.unexpected }
            var length = min(FragmentedAudio.headLength, range.upperBound - range.lowerBound)
            while true {
                let head = try await load(range.lowerBound..<range.lowerBound + length)
                var needed: Int64?
                if let fragment = try FragmentedAudio.fragment(head, at: range.lowerBound, defaults: defaults, needed: &needed) {
                    return fragment
                }
                guard let longer = needed, longer > length, range.lowerBound + longer <= range.upperBound else {
                    throw OnlineFailure.unexpected
                }
                length = longer
            }
        }
        let file = try FragmentedAudio(initialization: initialization, fragments: fragments, mediaSize: link.size)
        return RemoteAudio(
            origin: .youtube(id: id, client: client),
            fileExtension: "m4a",
            duration: file.duration,
            header: file.header,
            parts: [RemoteAudio.Part(url: link.url, size: link.size)],
            requestHeaders: headers
        )
    }

    /// The links are signed and expire after some hours. They are never written anywhere.
    private func link(_ id: String, client: Int) async throws -> Link {
        guard Self.isID(id) else { throw OnlineFailure.unavailable }
        let answer = try await post(
            "player",
            ["videoId": id, "contentCheckOk": true, "racyCheckOk": true],
            as: Self.clients[client]
        )
        let details = answer["videoDetails"]
        guard answer["playabilityStatus"]["status"].string == "OK", details["videoId"].string == id,
              !details["isLive"].isTrue, !details["isPrivate"].isTrue
        else { throw OnlineFailure.unavailable }

        for format in answer["streamingData"]["adaptiveFormats"].list {
            // Dubbed videos have several sound tracks.
            let isOriginal = format["audioTrack"]["audioIsDefault"].int.map { $0 != 0 } ?? true
            guard format["itag"].int == 140, format["mimeType"].string?.hasPrefix("audio/mp4") == true, isOriginal,
                  let url = format["url"].string.flatMap(URL.init(string:)), url.scheme == "https",
                  url.host?.hasSuffix(".googlevideo.com") == true,
                  let size = format["contentLength"].string.flatMap(Int64.init),
                  size > 0, size < RemoteAudio.sizeLimit,
                  let initialization = Self.range(format["initRange"]), let index = Self.range(format["indexRange"]),
                  initialization.upperBound <= index.lowerBound, index.upperBound <= min(size, 1024 * 1024)
            else { continue }
            return Link(url: url, size: size, initialization: initialization, index: index)
        }
        throw OnlineFailure.unavailable
    }

    private static func range(_ field: JSON) -> Range<Int64>? {
        guard let start = field["start"].string.flatMap(Int64.init), let end = field["end"].string.flatMap(Int64.init),
              start >= 0, end >= start
        else { return nil }
        return start..<end + 1
    }

    // MARK: - Requests

    private func post(_ path: String, _ fields: [String: Any], as client: Client) async throws -> JSON {
        let visitor = try await visitorID()
        var body = fields
        var context: [String: Any] = client.device
        context["clientName"] = client.name
        context["clientVersion"] = client.version
        context["hl"] = "en"
        context["gl"] = "US"
        if let visitor { context["visitorData"] = visitor }
        body["context"] = ["client": context]

        var request = URLRequest(url: try HTTP.url("https://www.youtube.com/youtubei/v1/\(path)", [("prettyPrint", "false")]))
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        if let visitor { request.setValue(visitor, forHTTPHeaderField: "X-Goog-Visitor-Id") }
        return try JSON(await HTTP.data(request))
    }

    private func visitorID() async throws -> String? {
        if let visitor, Date().timeIntervalSince(visitor.date) < 1800 { return visitor.id }
        let web = Self.web
        let context = ["client": ["clientName": web.name, "clientVersion": web.version, "hl": "en", "gl": "US"]]
        var request = URLRequest(url: try HTTP.url("https://www.youtube.com/youtubei/v1/visitor_id", [("prettyPrint", "false")]))
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: ["context": context])
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(web.userAgent, forHTTPHeaderField: "User-Agent")
        guard let id = try JSON(await HTTP.data(request))["responseContext"]["visitorData"].string else { return nil }
        visitor = (id, Date())
        return id
    }
}
