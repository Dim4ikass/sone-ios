import SwiftUI

/// Pins something or takes the pin away, for context menus.
struct PinButton: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var pins: PinStore
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var toasts: ToastCenter

    let pin: Pin

    var body: some View {
        let isPinned = pins.contains(pin)
        if pin.belongs(to: library.data, subscriptions: recommendations.subscriptions) {
            Button(action: toggle) {
                Label(localization[isPinned ? .unpin : .pin], systemImage: isPinned ? "pin.slash" : "pin")
            }
        }
    }

    private func toggle() {
        switch pins.toggle(pin, data: library.data, subscriptions: recommendations.subscriptions) {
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
    @EnvironmentObject private var recommendations: RecommendationStore

    /// Songs of the pinned albums and artists, by the ID of the pin.
    @State private var songs: [String: [String]] = [:]
    @State private var sorting = false

    private struct Request: Equatable {
        let pins: [Pin]
        let songs: Int
    }

    var body: some View {
        let shown = pins.pins.filter { $0.belongs(to: library.data, subscriptions: recommendations.subscriptions) }
        Group {
            if !shown.isEmpty {
                LazyVGrid(columns: CardGrid.columns, spacing: Metrics.gap) {
                    PaperForEach(shown) { pin in card(pin) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(localization[.pinned])
                .transition(.opacity)
            }
        }
        .animation(Motion.smooth, value: shown.map(\.id))
        .sheet(isPresented: $sorting) { PinOrder(home: false) }
        .task(id: Request(pins: pins.pins, songs: library.revision)) { await load() }
    }

    private func card(_ pin: Pin) -> some View {
        let list = pin.kind == .playlist ? library.playlist(pin.key) : nil
        let ids = songs[pin.id] ?? []
        let album = pin.kind == .album ? library.data.likedAlbums[pin.key] : nil
        let image = album?.release.map { Track.picture($0.cover, seed: $0.title) } ?? library.cover(ofSongs: ids)
        return NavigationLink(value: route(of: pin, ids)) {
            CompactCard(
                art: list.map { library.art(of: $0) } ?? CoverArt(image),
                title: list?.title ?? pin.title
            )
            .overlay(alignment: .topTrailing) { PinBadge() }
        }
        .buttonStyle(.pressable)
        .contextMenu {
            PinButton(pin: pin)
            if pins.pins.count > 1 {
                Button { sorting = true } label: { Label(localization[.sortPins], systemImage: "line.3.horizontal") }
            }
        }
    }

    private func route(of pin: Pin, _ ids: [String]) -> AppRoute {
        switch pin.kind {
        case .playlist: return .playlist(pin.key)
        case .album:
            if let album = library.data.likedAlbums[pin.key], album.release != nil { return album.route }
            return .album(LibraryAlbum(id: pin.key, title: pin.title, artist: pin.subtitle, trackIDs: ids))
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
                let ids = library.smartPlaylists[list]
                NavigationLink(value: AppRoute.smartPlaylist(list)) {
                    VStack(alignment: .leading, spacing: 5) {
                        SmartArtwork(list: list).frame(width: 140, height: 140)
                        Text(localization[list.titleKey]).font(.subheadline.weight(.medium)).lineLimit(2)
                        if let ids {
                            Text(ids.isEmpty ? localization[list.hintKey] : String(format: localization[.trackCount], ids.count))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        } else {
                            Text(localization[.loading]).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(width: 140, alignment: .leading)
                    .paperCard()
                }
                .buttonStyle(.pressable)
            }
        }
        .loadsSmartPlaylists()
    }
}

/// An odd first item spans the shelf. The remaining slots follow the user's order, including after hiding a row.
struct BlockCategories: View {
    @EnvironmentObject private var layout: LibraryLayoutStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @Environment(\.blockNightPalette) private var night
    @ScaledMetric(relativeTo: .body) private var columnWidth: CGFloat = 157

    var body: some View {
        let visible = layout.entries.filter(\.isVisible)
        let lead = visible.count % 2
        if !visible.isEmpty {
            VStack(spacing: 7) {
                if lead == 1, let first = visible.first {
                    slot(first.category, wide: true)
                }
                if visible.count > 1 {
                    let width = min(266, max(148, columnWidth))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: 7)], spacing: 7) {
                        ForEach(Array(visible.dropFirst(lead))) { entry in
                            slot(entry.category, wide: false)
                        }
                    }
                }
            }
        }
    }

    private func slot(_ category: LibraryCategory, wide: Bool) -> some View {
        let icon = sprite(category)
        let stone = RGB(night ? 0x29283E : 0x293438).color
        let label = localization[category.titleKey]
        return Button {
            router.open(.category(category))
        } label: {
            HStack(spacing: 8) {
                BlockSprite(rows: icon.rows, columns: 10)
                    .fill(icon.color)
                    .frame(width: 20, height: 20)
                    .shadow(color: .black.opacity(0.7), radius: 0, y: 2)
                    .accessibilityHidden(true)
                Text(label)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if wide {
                    BlockSprite(rows: [8, 12, 6, 3, 6, 12, 8], columns: 4)
                        .fill(icon.color)
                        .frame(width: 8, height: 14)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: wide ? 54 : 50, alignment: .leading)
            .background {
                Rectangle().fill(stone)
                    .overlay { icon.color.opacity(wide ? 0.13 : 0.05) }
                    .overlay { BlockBevel(depth: 3) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(label)
        .contextMenu { if category == .favorites { StartPinButton(.favorites) } }
    }

    /// Each icon has a 10 by 10 footprint and a distinct silhouette independent of its color.
    private func sprite(_ category: LibraryCategory) -> (rows: [Int], color: Color) {
        switch category {
        case .favorites:
            return ([0, 0x18C, 0x3CF, 0x3FF, 0x3FF, 0x1FE, 0xFC, 0x78, 0x30, 0], RGB(0xFF8388).color)
        case .playlists:
            return ([0, 0x3E0, 0, 0x3EF, 0x8, 0x3E8, 0x8, 0x38, 0x38, 0], RGB(0xFFE082).color)
        case .artists:
            return ([0x78, 0xFC, 0xFC, 0xFC, 0x279, 0x201, 0x102, 0xFC, 0x30, 0x78], RGB(0xC2A5FF).color)
        case .albums:
            return ([0x78, 0x1FE, 0x3FF, 0x3CF, 0x387, 0x387, 0x3CF, 0x3FF, 0x1FE, 0x78], RGB(0x7CE3F9).color)
        case .songs:
            return ([0x06, 0x7E, 0x7E, 0x42, 0x42, 0x42, 0x4E, 0x1CE, 0x1C0, 0], RGB(0xFFAFE9).color)
        case .downloaded:
            return ([0x30, 0x30, 0x30, 0x1FE, 0xFC, 0x78, 0x30, 0, 0x201, 0x3FF], RGB(0xADF189).color)
        case .radio:
            return ([0x102, 0x201, 0x285, 0x2B5, 0x2B5, 0x285, 0x231, 0x132, 0x78, 0xCC], RGB(0xFFAC70).color)
        }
    }
}
