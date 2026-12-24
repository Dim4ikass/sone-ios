import Foundation

/// The audio of one song on a server, seen as a single file that Core Audio can read.
///
/// The parts follow each other: one for YouTube, one per segment for SoundCloud. `header` comes before
/// them, see `FragmentedAudio`.
struct RemoteAudio {
    enum Origin: Equatable {
        /// `client` is the index in `YouTube.clients` that delivered the link, `itag` the number of the format.
        case youtube(id: String, client: Int, itag: Int64)
        case soundcloud(id: String, quality: StreamQuality)
    }

    struct Part {
        var url: URL
        let size: Int64
    }

    /// Longer than a track of eight hours. Protects the disk from a wrong answer.
    static let sizeLimit: Int64 = 512 * 1024 * 1024

    var origin: Origin
    /// "m4a" or "mp3".
    let fileExtension: String
    let duration: TimeInterval
    let header: Data
    var parts: [Part]
    var requestHeaders: [String: String] = [:]
    /// The highest quality that this file satisfies. `max` when the site has nothing better.
    var quality = StreamQuality.standard

    var size: Int64 { parts.reduce(Int64(header.count)) { $0 + $1.size } }

    func bytes(_ range: Range<Int64>) async throws -> Data {
        var pieces: [(url: URL, range: Range<Int64>, size: Int64)] = []
        var start = Int64(header.count)
        for part in parts {
            let needed = range.clamped(to: start..<start + part.size)
            if !needed.isEmpty { pieces.append((part.url, needed.lowerBound - start..<needed.upperBound - start, part.size)) }
            start += part.size
        }
        let headers = requestHeaders
        let loaded = try await pieces.concurrentMap(limit: 4) { piece in
            let (data, total) = try await HTTP.bytes(piece.range, of: piece.url, headers: headers)
            // Another file under the same address.
            guard total == piece.size else { throw OnlineFailure.unexpected }
            return data
        }
        let first = range.clamped(to: 0..<Int64(header.count))
        return loaded.reduce(into: Data(header[Int(first.lowerBound)..<Int(first.upperBound)])) { $0.append($1) }
    }

    /// Asks for a new link when the server does not accept the old one any more. Links to audio expire, and
    /// YouTube refuses some clients in the middle of a track.
    mutating func load(_ range: Range<Int64>) async throws -> Data {
        // Every client of YouTube gets a second chance.
        var renewalsLeft = YouTube.clients.count * 2
        while true {
            do {
                return try await bytes(range)
            } catch let error as OnlineFailure {
                guard error.isExpiredLink, renewalsLeft > 0 else { throw error }
                renewalsLeft -= 1
                self = try await renewed()
            }
        }
    }

    /// The same bytes under new links. YouTube is asked through another client every time.
    func renewed() async throws -> RemoteAudio {
        switch origin {
        case .youtube(let id, let client, let itag):
            return try await YouTube.shared.renew(self, id: id, itag: itag, after: client)
        case .soundcloud(let id, let quality):
            return try await SoundCloud.shared.renew(self, id: id, quality: quality)
        }
    }
}
