import SwiftUI

/// Pins something to the start screen or takes it away, for context menus.
struct StartPinButton: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var pins: StartPinStore
    @EnvironmentObject private var toasts: ToastCenter

    let pin: StartPin

    init(_ target: StartPin.Target) { pin = StartPin(target) }

    var body: some View {
        let isPinned = pins.contains(pin)
        Button(action: toggle) {
            Label(localization[isPinned ? .unpinFromStart : .pinToStart], systemImage: isPinned ? "pin.slash" : "pin")
        }
    }

    private func toggle() {
        switch withAnimation(Motion.smooth, { pins.toggle(pin) }) {
        case .pinned: toasts.show(localization[.pinned], symbolName: "pin.fill")
        case .unpinned: toasts.show(localization[.unpinned], symbolName: "pin.slash.fill")
        case .full:
            toasts.show(
                String(format: localization[.pinLimit], StartPinStore.limit), symbolName: "exclamationmark.circle.fill"
            )
        }
    }
}

/// Small pin in the corner of a card.
struct PinBadge: View {
    @Environment(\.appDesign) private var design

    init() {}

    var body: some View {
        Image(systemName: "pin.fill")
            .font(.system(size: 9, weight: .bold))
            .rotationEffect(.degrees(45))
            .foregroundStyle(.tint)
            .padding(7)
            // In Scrapbook on the paper, not in the room around it.
            .padding(design == .scrapbook ? Paper.room : EdgeInsets())
            .accessibilityHidden(true)
    }
}

/// The quick way to what is pinned and to the playlists that are played most often.
struct StartGrid: View {
    @EnvironmentObject private var explore: ExploreService

    var body: some View {
        StartTiles(played: explore.mostPlayed.map(\.id))
    }
}

/// Changes to charts and genres do not affect the playlist grid.
private struct StartTiles: View {
    let played: [String]
    @State private var sorting = false
    @Environment(\.appDesign) private var design
    @Environment(\.accessibilityReduceMotion) private var reduced

    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var pins: StartPinStore
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        let tiles = StartPinStore.tiles(
            pins: pins.pins, played: played, all: library.data.playlists.map(\.id)
        )
        Group {
            if tiles.isEmpty {
                VStack(alignment: .leading, spacing: Metrics.gap) {
                    Text(localization[.homePlaylistsHint])
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    AccentButton(title: localization[.quickAdd], symbolName: "plus") { router.quickAdd = .menu }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                GlassGroup(spacing: 0) {
                    let gap: CGFloat = design == .scrapbook ? 4 : (design == .blockworld ? 8 : 10)
                    VStack(spacing: gap) {
                        ForEach(0..<((tiles.count + 1) / 2), id: \.self) { row in
                            HStack(spacing: design == .scrapbook ? Metrics.gap : gap) {
                                ForEach(0..<min(2, tiles.count - row * 2), id: \.self) { column in
                                    let index = row * 2 + column
                                    shortcut(tiles[index]).environment(\.paperIndex, index)
                                }
                            }
                        }
                    }
                    .animation(reduced ? nil : Motion.tab, value: tiles)
                    .sheet(isPresented: $sorting) { PinOrder(home: true) }
                }
            }
        }
    }

    @ViewBuilder
    private func shortcut(_ tile: StartPinStore.Tile) -> some View {
        card(tile)
            .buttonStyle(.pressable)
            .frame(maxWidth: .infinity)
            .contextMenu {
                StartPinButton(tile.pin.target)
                if tile.isPinned && pins.pins.count > 1 {
                    Button { sorting = true } label: { Label(localization[.sortPins], systemImage: "line.3.horizontal") }
                }
            }
            .accessibilityHint(tile.isPinned ? localization[.pinned] : "")
    }

    @ViewBuilder
    private func card(_ tile: StartPinStore.Tile) -> some View {
        switch tile.pin.target {
        case .favorites:
            NavigationLink(value: AppRoute.category(.favorites)) {
                face(tile, title: localization[.favorites]) { FavoritesArt() }
            }
        case .playlist(let id):
            if let list = library.playlist(id) {
                NavigationLink(value: AppRoute.playlist(id)) {
                    face(tile, title: list.title) { ArtCover(art: library.art(of: list), cornerRadius: 0, size: .row) }
                }
            }
        case .station(let station):
            Button {
                if radio.station?.id == station.id { radio.togglePlayPause() } else { radio.play(station) }
            } label: {
                face(tile, title: station.name, isCurrent: radio.station?.id == station.id) {
                    StationLogo(station: station, cornerRadius: 0, size: .row)
                }
            }
        }
    }

    private func face<Picture: View>(
        _ tile: StartPinStore.Tile, title: String, isCurrent: Bool = false, @ViewBuilder picture: () -> Picture
    ) -> some View {
        CompactCard(title: title, isCurrent: isCurrent, picture: picture)
            .overlay(alignment: .topTrailing) { if tile.isPinned { PinBadge().transition(.opacity) } }
    }
}

/// A heart on the accent color, in place of a cover.
private struct FavoritesArt: View {
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let accent = theme.accent(for: colorScheme)
        LinearGradient(colors: [accent, accent.opacity(0.62)], startPoint: .top, endPoint: .bottom)
            .overlay {
                Image(systemName: "heart.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(theme.onAccent(for: colorScheme))
            }
    }
}
