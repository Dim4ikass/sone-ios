import SwiftUI

/// Pins something or takes the pin away, for context menus.
struct PinButton: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var pins: PinStore
    @EnvironmentObject private var toasts: ToastCenter

    let pin: Pin

    var body: some View {
        let isPinned = pins.contains(pin)
        Button(action: toggle) {
            Label(localization[isPinned ? .unpin : .pin], systemImage: isPinned ? "pin.slash" : "pin")
        }
    }

    private func toggle() {
        switch pins.toggle(pin) {
        case .pinned: toasts.show(localization[.pinned], symbolName: "pin.fill")
        case .unpinned: toasts.show(localization[.unpinned], symbolName: "pin.slash.fill")
        case .full:
            toasts.show(String(format: localization[.pinLimit], PinStore.limit), symbolName: "exclamationmark.circle.fill")
        }
    }
}

/// Up to four pinned things in two columns. Without any, it takes no room.
struct PinnedSection: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var pins: PinStore

    /// Songs of the pinned albums and artists, by the ID of the pin.
    @State private var songs: [String: [String]] = [:]

    private struct Request: Equatable {
        let pins: [Pin]
        let songs: Int
    }

    var body: some View {
        let shown = pins.pins.filter { $0.kind != .playlist || library.playlist($0.key) != nil }
        Group {
            if !shown.isEmpty {
                LazyVGrid(columns: CardGrid.columns, spacing: Metrics.gap) {
                    ForEach(shown) { pin in card(pin) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(localization[.pinned])
                .transition(.opacity)
            }
        }
        .animation(Motion.smooth, value: shown.map(\.id))
        .task(id: Request(pins: pins.pins, songs: library.data.items.count)) { await load() }
    }

    private func card(_ pin: Pin) -> some View {
        let list = pin.kind == .playlist ? library.playlist(pin.key) : nil
        let ids = songs[pin.id] ?? []
        return NavigationLink(value: route(of: pin, ids)) {
            CompactCard(
                art: list.map { library.art(of: $0) } ?? CoverArt(library.cover(ofSongs: ids)),
                title: list?.title ?? pin.title
            )
            .overlay(alignment: .topTrailing) {
                Image(systemName: "pin.fill")
                    .font(.system(size: 9, weight: .bold))
                    .rotationEffect(.degrees(45))
                    .foregroundStyle(.tint)
                    .padding(7)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.pressable)
        .contextMenu { PinButton(pin: pin) }
    }

    private func route(of pin: Pin, _ ids: [String]) -> AppRoute {
        switch pin.kind {
        case .playlist: return .playlist(pin.key)
        case .album: return .album(LibraryAlbum(id: pin.key, title: pin.title, artist: pin.subtitle, trackIDs: ids))
        case .artist: return .artist(ArtistLink(name: pin.title))
        }
    }

    private func load() async {
        var found: [String: [String]] = [:]
        if pins.pins.contains(where: { $0.kind == .album }) {
            guard let albums = try? await LibraryDatabase.shared.albums() else { return }
            for album in albums { found[Pin(album).id] = album.trackIDs }
        }
        if pins.pins.contains(where: { $0.kind == .artist }) {
            guard let artists = try? await LibraryDatabase.shared.artists() else { return }
            for artist in artists { found[Pin(artist).id] = artist.trackIDs }
        }
        guard !Task.isCancelled else { return }
        let wanted = Set(pins.pins.map(\.id))
        songs = found.filter { wanted.contains($0.key) }
    }
}

/// The computed playlists side by side.
struct SmartShelf: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    var body: some View {
        SectionView(localization[.smartPlaylists]) {
            CoverShelf(items: SmartPlaylist.allCases) { list in
                let ids = library.smartPlaylists[list] ?? []
                NavigationLink(value: AppRoute.smartPlaylist(list)) {
                    CoverCard(
                        art: library.art(ofSongs: ids),
                        title: localization[list.titleKey],
                        subtitle: String(format: localization[.trackCount], ids.count)
                    )
                }
                .buttonStyle(.pressable)
            }
        }
        .loadsSmartPlaylists()
    }
}
