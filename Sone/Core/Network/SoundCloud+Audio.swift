import Foundation

/// Choice of the format, links to the sound and the table of its segments.
extension SoundCloud {
    private struct Playlist {
        var initialization: URL?
        var segments: [URL]
    }

    struct Format {
        let address: String
        let isSegmented: Bool
        let isMP3: Bool
    }

    /// The forms in which SoundCloud offers a track.
    private enum Kind {
        /// One MP3 file with 128 kbit/s.
        case mp3
        case aac
        /// Segments with 160 kbit/s or more, the best that is there without a subscription.
        case highAAC
        /// Segments with about 96 kbit/s.
        case lowAAC
        case mp3Segments
    }

    private static func order(_ quality: StreamQuality) -> [Kind] {
        switch quality {
        case .saver: return [.lowAAC, .mp3, .mp3Segments, .aac, .highAAC]
        case .standard: return [.mp3, .aac, .highAAC, .lowAAC, .mp3Segments]
        case .max: return [.highAAC, .mp3, .aac, .lowAAC, .mp3Segments]
        }
    }

    /// Best first. Previews of 30 seconds and protected audio are left out.
    static func formats(_ entry: JSON, quality: StreamQuality) -> [Format] {
        guard entry["policy"].string != "SNIP", entry["policy"].string != "BLOCK" else { return [] }
        var found: [(kind: Kind, format: Format)] = []
        for item in entry["media"]["transcodings"].list where !item["snipped"].isTrue {
            guard let address = item["url"].string, let preset = item["preset"].string else { continue }
            let isMP3 = preset.hasPrefix("mp3"), isAAC = preset.hasPrefix("aac")
            switch item["format"]["protocol"].string {
            case "progressive" where isMP3 || isAAC:
                found.append((isMP3 ? .mp3 : .aac, Format(address: address, isSegmented: false, isMP3: isMP3)))
            case "hls" where isAAC:
                let isHigh = preset.contains("160") || preset.contains("256")
                found.append((isHigh ? .highAAC : .lowAAC, Format(address: address, isSegmented: true, isMP3: false)))
            case "hls" where isMP3:
                found.append((.mp3Segments, Format(address: address, isSegmented: true, isMP3: true)))
            default:
                // "cbc-encrypted-hls" and "ctr-encrypted-hls" are protected.
                continue
            }
        }
        return order(quality).flatMap { kind in found.filter { $0.kind == kind }.map(\.format) }
    }

    /// - Parameter track: The number of the track, or the address of its page.
    func audio(_ track: String, quality: StreamQuality) async throws -> RemoteAudio {
        let entry = try await entry(track)
        guard let id = entry["id"].int.map(String.init) else { throw OnlineFailure.unavailable }
        var failure: Error = OnlineFailure.unavailable
        for format in Self.formats(entry, quality: quality) {
            do {
                var audio = try await audio(format, of: entry, id: id)
                audio.origin = .soundcloud(id: id, quality: quality)
                // The same file may be all that there is for a higher quality too. Then nobody has to load it twice.
                audio.quality = StreamQuality.allCases.last { quality in
                    Self.formats(entry, quality: quality).first?.address == format.address
                } ?? quality
                return audio
            } catch let error as OnlineFailure {
                failure = error
            }
        }
        throw failure
    }

    /// New links for the same segments.
    func renew(_ audio: RemoteAudio, id: String, quality: StreamQuality) async throws -> RemoteAudio {
        let fresh = try await self.audio(id, quality: quality)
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
            origin: .soundcloud(id: id, quality: .standard), fileExtension: fileExtension, duration: duration, header: Data(), parts: parts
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
            origin: .soundcloud(id: id, quality: .standard), fileExtension: "m4a", duration: file.duration, header: file.header, parts: parts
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
}
