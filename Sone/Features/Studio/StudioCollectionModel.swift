import Foundation

/// Shared by local and online details. Ordering and filtering never change a stored list.
struct StudioCollectionData {
    let title: String
    var description = ""
    var artist: ArtistLink?
    var picture: Track?
    var list: LibraryPlaylist?
    var remote: DeezerPlaylist?
    var pin: Pin?
    var album: LibraryAlbum?
    var artistPage = false
    var localArtist = false
    var isMix = false
    var favorites = false
    var smart: SmartPlaylist?
    var ids: [String]?
    var tracks: [Track] = []
    var radioSource: RadioSource?

    var count: Int { ids?.count ?? tracks.count }
    var orders: [ListOrder] {
        list == nil ? [.original, .title, .artist] : ListOrder.allCases
    }
}

enum StudioCollectionPlayback {
    /// playRadio starts at index zero. Rotate once instead of playing the first song
    /// then jumping, and keep every other occurrence for the continuous queue.
    static func radioQueue(startingAt index: Int, in tracks: [Track]) -> [Track] {
        guard index > 0, tracks.indices.contains(index) else { return tracks }
        return Array(tracks[index...]) + tracks[..<index]
    }

    @MainActor static func play(
        _ track: Track, in queue: [Track], using audio: AudioEngineManager?, source: RadioSource?, isMix: Bool = false
    ) {
        guard let audio else { return }
        if let source, let index = queue.firstIndex(where: { $0.id == track.id }) {
            audio.playRadio(radioQueue(startingAt: index, in: queue), source: source)
        } else {
            audio.play(track, in: queue, isMix: isMix)
        }
    }
}

struct StudioCollectionQuery: Equatable {
    let revision: Int
    let ids: [String]?
    let tracks: [Track]
    let text: String
    let order: ListOrder

    func sameSource(_ other: StudioCollectionQuery?) -> Bool {
        guard let other else { return false }
        return revision == other.revision && ids == other.ids && tracks == other.tracks && order == other.order
    }
}

struct StudioCollectionSong: Identifiable {
    struct Key: Hashable {
        let trackID: String
        let occurrence: Int
    }
    let id: Key
    var indexID: String { "\(id.occurrence)\n\(id.trackID)" }
    let title: String
    let artist: String
    let track: Track?
    let added: Int64
}

/// Prepare a stable row identity before sorting. Missing local files keep their position and
/// description but are excluded from playback. Repeated entries keep distinct identities.
struct StudioCollectionSongs {
    var ordered: [StudioCollectionSong] = []
    var rows: [StudioCollectionSong] = []
    var visible: [String] = []
    var queue: [Track] = []
    var total: TimeInterval?
    var canDownload = false
    var liked: Set<String> = []
    var downloaded: Set<String> = []
    var letters: [LibraryLetter] = []

    static func prepare(
        _ query: StudioCollectionQuery, list: LibraryPlaylist?, snapshot: LibrarySnapshot
    ) -> StudioCollectionSongs {
        var all = [StudioCollectionSong]()
        var occurrences = [String: Int]()
        var duration = 0.0
        var complete = true
        let count = query.ids?.count ?? query.tracks.count
        all.reserveCapacity(count)
        for i in 0..<count {
            guard !Task.isCancelled else { return StudioCollectionSongs() }
            let key = query.ids?[i] ?? query.tracks[i].id
            let item = snapshot.items[key]
            var track = query.ids == nil ? query.tracks[i] : item?.playable
            if let list { track?.playlistID = list.id }
            let occurrence = occurrences[key, default: 0]
            occurrences[key] = occurrence + 1
            if let seconds = track?.duration, seconds > 0 { duration += seconds } else { complete = false }
            let added = list.flatMap { $0.entries.indices.contains(i) ? $0.entries[i].addedAt : nil } ?? 0
            all.append(StudioCollectionSong(
                id: .init(trackID: key, occurrence: occurrence),
                title: track?.title ?? item?.title ?? "",
                artist: track?.artist ?? item?.artist ?? "",
                track: track, added: added
            ))
        }
        let ordered = query.order.arrange(all, matching: "", age: { ~$0.added }) { ($0.title, $0.artist) }
        return StudioCollectionSongs(
            ordered: ordered, total: complete && count > 0 ? duration : nil,
            liked: Set(snapshot.favorites), downloaded: Set(snapshot.downloads)
        ).filtered(query.text)
    }

    /// The sort, metadata pass and favorite sets survive search keystrokes.
    func filtered(_ text: String) -> StudioCollectionSongs {
        var result = self
        let rows = ListOrder.original.arrange(ordered, matching: text) { ($0.title, $0.artist) }
        result.rows = rows
        result.visible = rows.map(\.id.trackID)
        result.queue = rows.compactMap(\.track)
        result.canDownload = result.queue.contains { $0.site != nil }
        return result
    }

    /// The detached operation only owns snapshots. Stop older requests when the query changes.
    static func load(
        _ query: StudioCollectionQuery, list: LibraryPlaylist?, snapshot: LibrarySnapshot,
        existing: StudioCollectionSongs? = nil
    ) async -> StudioCollectionSongs {
        let task = Task.detached(priority: .userInitiated) {
            var result = existing?.filtered(query.text) ?? prepare(query, list: list, snapshot: snapshot)
            if query.order == .title || query.order == .artist {
                result.letters = LibraryLetter.sections(result.rows, key: { $0.indexID }) {
                    query.order == .artist ? $0.artist : $0.title
                }
            }
            return result
        }
        return await withTaskCancellationHandler(operation: { await task.value }, onCancel: { task.cancel() })
    }
}

/// Only a finger-driven pull counts. Keyboard and safe-area changes cannot arm the field.
struct StudioCollectionPull {
    private var pull = HomePull()
    mutating func begin() { pull.begin() }
    mutating func update(_ y: CGFloat) {
        pull.update(Int(min(1, max(0, -y / 48)) * CGFloat(HomePull.threshold)))
    }
    mutating func finish() -> Bool { pull.finish() }

    static func collapse(_ y: CGFloat, height: CGFloat) -> CGFloat {
        min(1, max(0, y / max(1, height)))
    }
}
