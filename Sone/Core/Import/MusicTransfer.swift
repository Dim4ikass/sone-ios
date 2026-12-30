import Foundation

/// A preview contains metadata only. Selecting a subset preserves the order in the export.
struct MusicTransfer {
    struct List {
        let title: String
        /// Favorites have no playlist key.
        let key: String?
        var tracks: [OnlineTrack] = []
        var names: [SongLine] = []
        var count: Int { tracks.count + names.count }
    }

    let name: String
    var lists: [List] = []
    var skipped = 0

    func selecting(_ indices: Set<Int>) -> MusicTransfer {
        MusicTransfer(name: name, lists: lists.indices.filter(indices.contains).map { lists[$0] }, skipped: skipped)
    }

    static func spotify(_ profile: ImportedProfile) -> MusicTransfer {
        var result = MusicTransfer(name: profile.name, skipped: profile.skipped)
        if !profile.liked.isEmpty { result.lists.append(List(title: "", key: nil, tracks: profile.liked)) }
        for item in profile.playlists {
            result.lists.append(List(title: item.title, key: item.key, tracks: item.tracks))
        }
        return result
    }

    static func load(_ file: URL) throws -> MusicTransfer {
        if file.pathExtension.lowercased() == "xml" {
            return try PlaylistImporter.withReadAccess(file, limit: 128 * 1024 * 1024) { url in
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                if try handle.read(upToCount: 6) == Data("bplist".utf8) {
                    guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 32 * 1024 * 1024 else {
                        throw PlaylistImportFailure.file
                    }
                    return try apple(Data(contentsOf: url))
                }
                guard let stream = InputStream(url: url) else { throw PlaylistImportFailure.file }
                return try AppleMusicXML().read(stream)
            }
        }
        if PlaylistImporter.isZip(file) { return spotify(try PlaylistImporter.load(zip: file)) }
        let list = try PlaylistImporter.load(csv: file)
        var profile = ImportedProfile(name: list.title)
        if LikedSongs.isName(file.lastPathComponent) { profile.liked = list.tracks }
        else { profile.playlists = [list] }
        return spotify(profile)
    }

    /// The data entry point is also used for the bounded binary plist fallback and isolated fixtures.
    static func apple(_ data: Data) throws -> MusicTransfer {
        guard data.starts(with: "bplist".utf8) else { return try AppleMusicXML().read(InputStream(data: data)) }
        typealias Row = [String: Any]
        guard data.count <= 32 * 1024 * 1024,
              let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? Row,
              let tracks = root["Tracks"] as? Row else { throw PlaylistImportFailure.file }
        var collection = AppleCollection()
        for case let track as Row in tracks.values {
            try Task.checkCancellation()
            collection.addTrack(track)
        }
        for row in root["Playlists"] as? [Row] ?? [] {
            guard let items = row["Playlist Items"] as? [Row] else { continue }
            collection.addList(row, ids: items.compactMap { $0["Track ID"] as? Int })
        }
        return try collection.transfer()
    }
}

/// Keep only playable metadata and integer references, irrespective of how much else was in the export.
struct AppleCollection {
    private var songs: [Int: SongLine] = [:]
    private var favorites = Set<Int>()
    private var playlists: [(title: String, key: String, ids: [Int])] = []

    init() {}

    mutating func addTrack(_ track: [String: Any]) {
        guard let id = track["Track ID"] as? Int, track["Podcast"] as? Bool != true,
              track["Has Video"] as? Bool != true,
              let artist = (track["Artist"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              let title = (track["Name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !artist.isEmpty, !title.isEmpty else { return }
        let ms = track["Total Time"] as? Int ?? 0
        songs[id] = SongLine(artist: artist, title: title, duration: Double(max(0, ms)) / 1000)
        if track["Loved"] as? Bool == true || track["Favorite"] as? Bool == true { favorites.insert(id) }
    }

    mutating func addList(_ row: [String: Any], ids: [Int]) {
        guard row["Master"] as? Bool != true, row["Folder"] as? Bool != true, row["Distinguished Kind"] == nil,
              let title = row["Name"] as? String, !title.isEmpty else { return }
        let key = row["Playlist Persistent ID"] as? String ?? title.lowercased()
        playlists.append((title, "apple:" + key, ids))
    }

    func transfer() throws -> MusicTransfer {
        guard !songs.isEmpty else { throw PlaylistImportFailure.noSongs }
        var result = MusicTransfer(name: "Apple Music")
        if !favorites.isEmpty {
            result.lists.append(.init(title: "", key: nil, names: favorites.sorted().compactMap { songs[$0] }))
        }
        for list in playlists {
            try Task.checkCancellation()
            var seen = Set<Int>()
            let names = list.ids.compactMap { seen.insert($0).inserted ? songs[$0] : nil }
            guard !names.isEmpty else { result.skipped += 1; continue }
            result.lists.append(.init(title: list.title, key: list.key, names: names))
        }
        if !result.lists.contains(where: { $0.key != nil }) {
            result.lists.append(.init(title: result.name, key: "apple:library", names: songs.keys.sorted().compactMap { songs[$0] }))
        }
        return result
    }
}
