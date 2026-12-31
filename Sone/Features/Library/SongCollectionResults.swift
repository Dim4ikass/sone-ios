import Combine
import Foundation

/// One cancellable query supplies the displayed rows, playback order and alphabet together.
@MainActor
final class SongCollectionResults: ObservableObject {
    let display = LibraryDisplay()
    @Published private(set) var songs = StudioCollectionSongs()
    private(set) var answered: StudioCollectionQuery?

    @discardableResult
    func load(_ query: StudioCollectionQuery, list: LibraryPlaylist? = nil, snapshot: LibrarySnapshot) async -> Bool {
        guard answered != query else { return false }
        if !query.text.isEmpty && query.text != answered?.text {
            do { try await Task.sleep(for: .milliseconds(110)) } catch { return false }
        }
        guard !Task.isCancelled else { return false }
        let value = await StudioCollectionSongs.load(
            query, list: list, snapshot: snapshot, existing: songs, previous: answered
        )
        guard !Task.isCancelled else { return false }
        answered = query
        songs = value
        if display.letters != value.letters { display.letters = value.letters }
        return true
    }

    func chosen(_ selection: Set<String>?) -> [String] {
        guard let selection else { return [] }
        return songs.ordered.compactMap { selection.contains($0.id.trackID) ? $0.id.trackID : nil }
    }
}

extension StudioCollectionQuery {
    /// Keep old rows visible during debounce, but only act on the requested filter and order.
    /// A cover repair does not change the songs or their order.
    func canUseResults(from answer: StudioCollectionQuery?) -> Bool {
        text == answer?.text && sameSource(answer)
    }

    @MainActor static func collection(
        _ library: LibraryStore, ids: [String]?, tracks: [Track] = [], playlistID: String? = nil,
        text: String, order: ListOrder
    ) -> Self {
        Self(revision: library.collectionRevision, ids: ids, tracks: tracks, text: text,
             order: order, artworkRevision: ids == nil ? 0 : library.artworkRevision, playlistID: playlistID)
    }
}
