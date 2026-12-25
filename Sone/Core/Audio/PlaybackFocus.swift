import Combine
import SwiftUI

/// The two things a row in a list has to know about the player. `AudioEngineManager` publishes far more than that, and
/// every row of every list would be built again with it.
@MainActor
final class PlaybackFocus: ObservableObject {
    @Published private(set) var trackID: Track.ID?
    @Published private(set) var isPlaying = false

    private var cancellables = Set<AnyCancellable>()

    init(_ audio: AudioEngineManager) {
        audio.$currentTrack.sink { [weak self] track in self?.show(track?.id) }.store(in: &cancellables)
        audio.$state.sink { [weak self] state in self?.show(isPlaying: state == .playing) }.store(in: &cancellables)
    }

    private func show(_ id: Track.ID?) {
        if trackID != id { trackID = id }
    }

    private func show(isPlaying: Bool) {
        if self.isPlaying != isPlaying { self.isPlaying = isPlaying }
    }
}

/// Changes when a play was written down, every half a minute while music plays. Only the lists that are made from the
/// history observe it, see `historyTask`.
@MainActor
final class PlayHistory: ObservableObject {
    @Published private(set) var revision = 0

    func didChange() { revision += 1 }
}

/// The songs of a running import are counted here, so that only the bar that shows them is drawn again.
@MainActor
final class ImportMeter: ObservableObject {
    @Published var progress: ImportProgress?
}

/// The share that has arrived of every song that waits or loads. Changes many times a second.
@MainActor
final class DownloadMeter: ObservableObject {
    @Published private(set) var shares: [Track.ID: Double] = [:]

    /// Smaller steps cannot be seen on a ring.
    private static let step = 0.02

    func set(_ share: Double?, of id: Track.ID) { shares[id] = share }

    func advance(to share: Double, of id: Track.ID) {
        let shown = shares[id] ?? 0
        guard share - shown >= Self.step || (share >= 1 && shown < 1) else { return }
        shares[id] = share
    }
}

private struct EngineKey: EnvironmentKey {
    static let defaultValue: AudioEngineManager? = nil
}

private struct LibraryKey: EnvironmentKey {
    static let defaultValue: LibraryStore? = nil
}

extension EnvironmentValues {
    /// For views that only give orders to the player. Nothing is drawn again when it changes.
    var engine: AudioEngineManager? {
        get { self[EngineKey.self] }
        set { self[EngineKey.self] = newValue }
    }

    /// For views that only give orders to the library.
    var libraryActions: LibraryStore? {
        get { self[LibraryKey.self] }
        set { self[LibraryKey.self] = newValue }
    }
}

/// Runs its work again when a play was written down. The screen around it is not built again for that. While the music
/// plays behind a locked display nobody can see the lists, so they wait until the app is back.
private struct HistoryTask<ID: Equatable>: ViewModifier {
    @EnvironmentObject private var history: PlayHistory
    @Environment(\.scenePhase) private var scenePhase

    private struct Request: Equatable {
        let id: ID
        let revision: Int
    }

    /// The last request that was answered.
    @State private var answered: Request?

    private let id: ID
    private let work: () async -> Void

    init(id: ID, work: @escaping () async -> Void) {
        self.id = id
        self.work = work
    }

    func body(content: Content) -> some View {
        let request = Request(id: id, revision: history.revision)
        content.task(id: scenePhase == .background ? answered : request) {
            guard scenePhase != .background, request != answered else { return }
            await work()
            if !Task.isCancelled { answered = request }
        }
    }
}

extension View {
    /// - Parameter id: The work also runs again when this changes.
    func historyTask<ID: Equatable>(id: ID, _ work: @escaping () async -> Void) -> some View {
        modifier(HistoryTask(id: id, work: work))
    }
}
