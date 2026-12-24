import Foundation
import UniformTypeIdentifiers

/// The songs of a playlist from somewhere else, before they are in the library.
struct ImportedPlaylist {
    /// Names the playlist in the column `source_url`. The same key updates the same playlist.
    let key: String
    let title: String
    let tracks: [OnlineTrack]
    /// The source has more songs than it gave away.
    var isPartial = false
}

enum PlaylistImportFailure: Error, Equatable {
    /// Not a link to a playlist, an album or a song of the four sites.
    case link
    /// Not a CSV from Exportify.
    case file
    /// Private, deleted or without a single song.
    case empty
}

/// Brings playlists into the library: by link from YouTube, SoundCloud, Spotify and Deezer, and from
/// the CSV files of Exportify. Songs from Spotify and Deezer get their audio from YouTube or
/// SoundCloud when they are played, see `SongResolver`.
enum PlaylistImporter {
    static let contentTypes: [UTType] = [.commaSeparatedText]
    /// Protects from lists without an end.
    static let limit = 2000

    static func isCSV(_ url: URL) -> Bool { url.pathExtension.lowercased() == "csv" }

    // MARK: - Link

    static func load(_ text: String) async throws -> ImportedPlaylist {
        guard let link = try await PlaylistLink.resolve(text) else { throw PlaylistImportFailure.link }
        let playlist: ImportedPlaylist
        do {
            switch link {
            case .youtubePlaylist(let id):
                playlist = try await YouTube.shared.playlist(id, key: link.canonical)
            case .youtubeVideo(let id):
                playlist = try await YouTube.shared.single(id, key: link.canonical)
            case .soundcloud(let address):
                playlist = try await SoundCloud.shared.playlist(address)
            case .spotify(let kind, let id):
                playlist = try await Spotify.playlist(kind, id, key: link.canonical)
            case .deezer(let kind, let id):
                playlist = try await Deezer.playlist(kind, id, key: link.canonical)
            }
        } catch OnlineFailure.unavailable, OnlineFailure.refused(404) {
            throw PlaylistImportFailure.empty
        }
        guard !playlist.tracks.isEmpty else { throw PlaylistImportFailure.empty }
        return playlist
    }

    // MARK: - CSV

    /// The playlist is called like the file, because the file does not contain its name.
    static func load(csv source: URL) throws -> ImportedPlaylist {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        guard isCSV(source) else { throw PlaylistImportFailure.file }

        var coordinationError: NSError?
        var result: Result<Data, Error> = .failure(PlaylistImportFailure.file)
        // The coordinator downloads the file first if it still lives in iCloud.
        NSFileCoordinator().coordinate(readingItemAt: source, options: .withoutChanges, error: &coordinationError) { url in
            result = Result {
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= ExportifyCSV.sizeLimit else { throw PlaylistImportFailure.file }
                return try Data(contentsOf: url)
            }
        }
        if let error = coordinationError { throw error }
        return try playlist(csv: result.get(), name: source.deletingPathExtension().lastPathComponent)
    }

    static func playlist(csv data: Data, name: String) throws -> ImportedPlaylist {
        do {
            return ImportedPlaylist(key: "csv:" + name.lowercased(), title: name, tracks: try ExportifyCSV.tracks(data))
        } catch ExportifyCSV.Failure.noSongs {
            throw PlaylistImportFailure.empty
        } catch is ExportifyCSV.Failure {
            throw PlaylistImportFailure.file
        }
    }
}

/// Reads what the embedded player of Spotify shows. It needs no account, but ends after 100 songs.
enum Spotify {
    private static let songLimit = 100

    static func playlist(_ kind: PlaylistLink.Kind, _ id: String, key: String) async throws -> ImportedPlaylist {
        var request = URLRequest(url: try HTTP.url("https://open.spotify.com/embed/\(kind.rawValue)/\(id)", []))
        request.setValue(HTTP.browser, forHTTPHeaderField: "User-Agent")
        let page = String(decoding: try await HTTP.data(request), as: UTF8.self)
        guard let tag = page.range(of: "id=\"__NEXT_DATA__\""), let open = page.range(of: ">", range: tag.upperBound..<page.endIndex),
              let close = page.range(of: "</script>", range: open.upperBound..<page.endIndex)
        else { throw OnlineFailure.unexpected }
        let data = try JSON(Data(page[open.upperBound..<close.lowerBound].utf8))
        let entity = data["props"]["pageProps"]["state"]["data"]["entity"]
        guard let title = (entity["title"].string ?? entity["name"].string) else { throw OnlineFailure.unavailable }

        // The songs of a playlist have no cover here. The picture of the playlist is not theirs, `CoverFinder`
        // gets the right ones. An album shares one cover.
        let common = kind == .playlist ? nil : cover(entity)
        let rows = kind == .track ? [entity] : entity["trackList"].list
        let tracks = rows.compactMap { row -> OnlineTrack? in
            track(row, id: kind == .track ? id : nil, album: kind == .album ? title : nil, cover: cover(row) ?? common)
        }
        return ImportedPlaylist(key: key, title: title, tracks: tracks, isPartial: tracks.count >= songLimit)
    }

    private static func track(_ row: JSON, id known: String?, album: String?, cover: String?) -> OnlineTrack? {
        let prefix = "spotify:track:"
        let own = row["uri"].string.flatMap { $0.hasPrefix(prefix) ? String($0.dropFirst(prefix.count)) : nil }
        guard let id = own ?? known, PlaylistLink.isSpotifyID(id),
              let title = row["title"].string ?? row["name"].string else { return nil }
        let names = row["artists"].list.compactMap { $0["name"].string }
        // The names are separated by a comma and a space that does not break.
        let artist = names.isEmpty
            ? (row["subtitle"].string ?? row["artist"].string ?? "").replacingOccurrences(of: "\u{A0}", with: " ")
            : names.joined(separator: ", ")
        let length = row["duration"].double ?? row["duration"]["totalMilliseconds"].double ?? 0
        return OnlineTrack(
            site: .spotify, id: id, page: "https://open.spotify.com/track/\(id)", title: title, artist: artist,
            album: album ?? row["album"]["name"].string ?? title, duration: max(0, length) / 1000,
            cover: cover, hasGenericCover: cover == nil
        )
    }

    private static func cover(_ entity: JSON) -> String? {
        func largest(_ images: [JSON]) -> String? {
            images.max { ($0["maxWidth"].int ?? $0["width"].int ?? 0) < ($1["maxWidth"].int ?? $1["width"].int ?? 0) }?["url"].string
        }
        let addresses = [
            largest(entity["visualIdentity"]["image"].list),
            entity["visualIdentity"]["image"]["url"].string,
            largest(entity["coverArt"]["sources"].list),
            largest(entity["album"]["coverArt"]["sources"].list),
            entity["imageUrl"].string
        ]
        return addresses.compactMap { $0 }.first(where: RemoteCovers.isAllowed).map(CoverAddress.best)
    }
}
