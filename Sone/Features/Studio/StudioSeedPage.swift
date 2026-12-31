import SwiftUI

/// A seed is navigation context, never a second playback queue.
enum StudioRadioSeed: Hashable {
    case artist(ArtistLink)
    case track(Track)

    static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.artist(let a), .artist(let b)): return a == b
        case (.track(let a), .track(let b)): return a.id == b.id
        default: return false
        }
    }

    func hash(into hasher: inout Hasher) {
        switch self {
        case .artist(let link): hasher.combine(0); hasher.combine(link)
        case .track(let seed): hasher.combine(1); hasher.combine(seed.id)
        }
    }

    var artist: ArtistLink? {
        switch self {
        case .artist(let link): return link
        case .track(let seed):
            return seed.artist.flatMap(Credits.primary).map { ArtistLink(name: $0) }
        }
    }

    var source: RadioSource {
        switch self {
        case .artist(let link): return .artist(name: link.name, deezerID: link.deezerID)
        case .track(let seed): return .track(id: seed.id, title: seed.title, artist: seed.artist)
        }
    }

    @MainActor func title(_ text: LocalizationManager) -> String {
        switch self {
        case .artist(let link): return String(format: text[.artistRadioTitle], link.name)
        case .track(let seed): return String(format: text[.trackRadioTitle], seed.title)
        }
    }

    /// Match the existing radio actions: a track seed goes first, an artist stream uses the supplied order.
    func ordered(_ tracks: [Track]) -> [Track] {
        switch self {
        case .artist: return tracks
        case .track(let seed):
            let similar = tracks.filter { $0.id != seed.id }
            return similar.isEmpty ? [] : [seed] + similar
        }
    }

    func load() async throws -> [Track] {
        switch self {
        case .artist(let link):
            return try await RadioService.artistRadio(name: link.name, deezerID: link.deezerID)
        case .track(let seed):
            return ordered(try await RadioService.trackRadio(track: seed, exclude: [seed.id]))
        }
    }

    func message(empty: Bool) -> L10nKey {
        switch self {
        case .artist: return empty ? .artistRadioEmpty : .artistRadioError
        case .track: return empty ? .trackRadioEmpty : .trackRadioError
        }
    }
}

struct StudioSeedPage: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.isActiveTab) private var active
    @Environment(\.scenePhase) private var phase
    @State private var songs: [Track] = []
    @State private var problem: L10nKey?
    @State private var attempt = 0
    let seed: StudioRadioSeed
    let classic: Bool

    init(seed: StudioRadioSeed, classic: Bool = false) {
        self.seed = seed
        self.classic = classic
    }

    var body: some View {
        let title = seed.title(localization)
        let visible = active && phase == .active
        Group {
            if classic {
                HomeRadioPage(seed: seed, songs: songs, problem: problem) { attempt += 1 }
            } else if problem == nil {
                StudioCollectionView(StudioCollectionData(
                    title: title, artist: seed.artist, picture: songs.first, tracks: songs, radioSource: seed.source
                ), loading: songs.isEmpty)
            } else {
                StudioExploreStatus(title: title, problem: problem) { attempt += 1 }
            }
        }
        .task(id: visible ? attempt : -1) {
            guard visible, songs.isEmpty else { return }
            problem = nil
            do {
                let found = try await seed.load()
                guard !Task.isCancelled else { return }
                if found.isEmpty { problem = seed.message(empty: true) }
                else { songs = found }
            } catch {
                if !Task.isCancelled { problem = seed.message(empty: false) }
            }
        }
    }
}
