import SwiftUI

/// "Continue listening": playlists and albums that were played. Hidden while there is nothing to show.
struct HomeResumeShelf: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @ObservedObject private var store: HomeResumeStore

    init(store: HomeResumeStore) {
        self.store = store
    }

    private struct Card: Identifiable {
        let id: String
        let route: AppRoute
        let art: CoverArt
        let title: String
        let subtitle: String
    }

    var body: some View {
        let cards = store.items.compactMap(card)
        if !cards.isEmpty {
            SectionView(localization[.resumeRowTitle]) {
                CoverShelf(items: cards) { card in
                    NavigationLink(value: card.route) {
                        CoverCard(art: card.art, title: card.title, subtitle: card.subtitle, width: 138)
                    }
                    .buttonStyle(.pressable(haptic: true))
                }
            }
        }
    }

    /// From the library as it is now, so that a renamed or deleted list shows at once.
    private func card(_ item: HomeResumeItem) -> Card? {
        switch item.kind {
        case .playlist(let id):
            guard let list = library.data.playlists.first(where: { $0.id == id }),
                  list.entries.contains(where: { library.data.items[$0.trackID]?.playable != nil }) else { return nil }
            return Card(
                id: item.id, route: .playlist(id), art: library.art(of: list),
                title: list.title, subtitle: localization[.resumeRowPlaylist]
            )
        case .album(var album):
            album.trackIDs = album.trackIDs.filter { library.data.items[$0] != nil }
            guard album.trackIDs.contains(where: { library.data.items[$0]?.playable != nil }) else { return nil }
            return Card(
                id: item.id, route: .album(album), art: CoverArt(library.cover(ofSongs: album.trackIDs)),
                title: album.title,
                subtitle: [localization[.resumeRowAlbum], album.artist].filter { !$0.isEmpty }.joined(separator: " · ")
            )
        }
    }
}

/// Writes the album down when the player starts on exactly its songs while its screen is there.
private struct HomeResumeRecorder: ViewModifier {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var focus: PlaybackFocus
    @EnvironmentObject private var library: LibraryStore

    let album: LibraryAlbum

    func body(content: Content) -> some View {
        content
            .onChange(of: focus.trackID) { _, _ in record() }
            .onChange(of: focus.isPlaying) { _, _ in record() }
    }

    private func record() {
        // A paused queue of the last launch or a radio stream is not a start of the album.
        guard let audio, audio.isActive, audio.radioSource == nil else { return }
        let songs = album.trackIDs.filter { library.data.items[$0]?.playable != nil }
        guard HomeResume.isQueue(audio.queue.list, of: songs) else { return }
        Task { await HomeResumeStore.shared.remember(album) }
    }
}

extension View {
    /// For the screen of an album, so that it can appear on Home under "continue listening".
    func recordsHomeResume(of album: LibraryAlbum) -> some View {
        modifier(HomeResumeRecorder(album: album))
    }
}
