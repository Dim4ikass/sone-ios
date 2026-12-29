import Foundation

/// Links to the sound of a video and the table of its fragments.
extension YouTube {
    private struct Link {
        /// Number of the format.
        let itag: Int64
        let quality: StreamQuality
        let url: URL
        let size: Int64
        let initialization: Range<Int64>
        let index: Range<Int64>
    }

    /// 139 is HE-AAC with about 50 kbit/s, 140 AAC with 128, and 141 AAC with 256. The last one is only there for
    /// subscribers of YouTube, so in most cases the standard is the best.
    private static func itags(_ quality: StreamQuality) -> [Int64] {
        switch quality {
        case .saver: return [139, 140]
        case .standard: return [140]
        case .max: return [141, 140]
        }
    }

    /// Asks one client after the other until the link of one works.
    func audio(_ id: String, quality: StreamQuality) async throws -> RemoteAudio {
        var failure: Error = OnlineFailure.unavailable
        let first = preferred
        for step in Self.clients.indices {
            let client = (first + step) % Self.clients.count
            do {
                let audio = try await audio(id, client: client, quality: quality)
                preferred = client
                return audio
            } catch let error as OnlineFailure {
                // Every further request would only make the pause longer.
                if error == .rateLimited { throw error }
                failure = error
            }
        }
        throw failure
    }

    /// New links for the same file, from the clients after `client`.
    func renew(_ audio: RemoteAudio, id: String, itag: Int64, after client: Int) async throws -> RemoteAudio {
        var failure: Error = OnlineFailure.unavailable
        for step in 1...Self.clients.count {
            let next = (client + step) % Self.clients.count
            do {
                let link = try await link(id, client: next) { _ in [itag] }
                // Another version of the file cannot continue the one that has begun.
                guard audio.parts.count == 1, link.size == audio.parts[0].size else { throw OnlineFailure.unexpected }
                var audio = audio
                audio.origin = .youtube(id: id, client: next, itag: itag)
                audio.parts[0].url = link.url
                audio.requestHeaders = ["User-Agent": Self.clients[next].userAgent]
                preferred = next
                return audio
            } catch let error as OnlineFailure {
                if error == .rateLimited { throw error }
                failure = error
            }
        }
        throw failure
    }

    private func audio(_ id: String, client: Int, quality: StreamQuality) async throws -> RemoteAudio {
        let link = try await link(id, client: client, quality: quality, itags: Self.itags)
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
            origin: .youtube(id: id, client: client, itag: link.itag),
            fileExtension: "m4a",
            duration: file.duration,
            header: file.header,
            parts: [RemoteAudio.Part(url: link.url, size: link.size)],
            requestHeaders: headers,
            quality: link.quality
        )
    }

    /// The links are signed and expire after some hours. They are never written anywhere.
    /// - Parameter itags: The formats that suit a quality, best first.
    private func link(
        _ id: String, client: Int, quality: StreamQuality = .standard, itags: (StreamQuality) -> [Int64]
    ) async throws -> Link {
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

        var links: [Int64: Link] = [:]
        for format in answer["streamingData"]["adaptiveFormats"].list {
            // Dubbed videos have several sound tracks.
            let isOriginal = format["audioTrack"]["audioIsDefault"].int.map { $0 != 0 } ?? true
            guard let itag = format["itag"].int, links[itag] == nil, format["mimeType"].string?.hasPrefix("audio/mp4") == true, isOriginal,
                  let url = format["url"].string.flatMap(URL.init(string:)), url.scheme == "https",
                  url.host?.hasSuffix(".googlevideo.com") == true,
                  let size = format["contentLength"].string.flatMap(Int64.init),
                  size > 0, size < RemoteAudio.sizeLimit,
                  let initialization = Self.range(format["initRange"]), let index = Self.range(format["indexRange"]),
                  initialization.upperBound <= index.lowerBound, index.upperBound <= min(size, 1024 * 1024)
            else { continue }
            links[itag] = Link(
                itag: itag, quality: quality, url: url, size: size, initialization: initialization, index: index
            )
        }
        func best(_ quality: StreamQuality) -> Link? { itags(quality).lazy.compactMap { links[$0] }.first }
        guard let link = best(quality) else { throw OnlineFailure.unavailable }
        // The same file may be all that there is for a higher quality too. Then nobody has to load it twice.
        let highest = StreamQuality.allCases.last { best($0)?.itag == link.itag } ?? quality
        return Link(
            itag: link.itag, quality: highest, url: link.url, size: link.size, initialization: link.initialization,
            index: link.index
        )
    }

    private static func range(_ field: JSON) -> Range<Int64>? {
        guard let start = field["start"].string.flatMap(Int64.init), let end = field["end"].string.flatMap(Int64.init),
              start >= 0, end >= start
        else { return nil }
        return start..<end + 1
    }
}
