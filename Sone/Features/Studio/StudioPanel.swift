import SwiftUI

extension View {
    /// Native scroll-to-expand and drag-to-dismiss share the same presentation.
    @MainActor func studioPanel(large: Bool = false) -> some View {
        foregroundStyle(Color.white)
            .environment(\.barHeight, 0)
            .tint(Studio.green)
            .presentationDetents(large ? [.large] : [.medium, .large])
            .presentationBackground { RGB(0x242424).color }
            .presentationDragIndicator(.visible)
            .environment(\.colorScheme, .dark)
    }

    @MainActor func studioTrackMenus() -> some View { modifier(StudioMenuHost()) }

    @MainActor func studioHold(track: Track, extras: TrackMenuExtras = TrackMenuExtras()) -> some View {
        modifier(StudioHold(target: .track(track, extras)))
    }

    @MainActor func studioHold(list: LibraryPlaylist) -> some View {
        modifier(StudioHold(target: .playlist(list)))
    }

    @MainActor func studioHold(album: LibraryAlbum) -> some View {
        modifier(StudioHold(target: .album(album)))
    }

    @MainActor func studioHold(station: RadioStation) -> some View {
        modifier(StudioHold(target: .station(station)))
    }
}

struct StudioActionRow: View {
    @EnvironmentObject private var localization: LocalizationManager
    let symbol: String
    let title: L10nKey
    var destructive = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            StudioActionLabel(symbol: symbol, title: localization[title])
                .foregroundStyle(destructive ? Color.red : Color.white)
        }
        .buttonStyle(.pressable)
    }
}

struct StudioActionLabel: View {
    let symbol: String
    let title: String

    var body: some View {
        HStack(spacing: 16) {
            StudioIcon(symbol: symbol)
            Text(title).font(.body).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct StudioActionHeader<Artwork: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let subtitle: String
    @ViewBuilder let artwork: () -> Artwork

    var body: some View {
        HStack(spacing: 12) {
            artwork().frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline.weight(.bold)).lineLimit(2).accessibilityAddTraits(.isHeader)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.subheadline).foregroundStyle(Studio.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            StudioButton(symbol: "chevron.down", title: .done) { dismiss() }
        }
        .padding(.leading, 20).padding(.trailing, 10)
        .padding(.top, 24).padding(.bottom, 12)
    }
}

private enum StudioMenuTarget: Identifiable {
    case track(Track, TrackMenuExtras), playlist(LibraryPlaylist), album(LibraryAlbum), station(RadioStation)

    var id: String {
        switch self {
        case .track(let track, _): return "track\n" + track.id
        case .playlist(let list): return "playlist\n" + list.id
        case .album(let album): return "album\n" + album.id
        case .station(let station): return "station\n" + station.id
        }
    }
}

// Rows send a single request to the root and never subscribe to its sheet state.
private struct StudioMenuKey: EnvironmentKey {
    static let defaultValue: ((StudioMenuTarget) -> Void)? = nil
}

private extension EnvironmentValues {
    var studioMenu: ((StudioMenuTarget) -> Void)? {
        get { self[StudioMenuKey.self] }
        set { self[StudioMenuKey.self] = newValue }
    }
}

private struct StudioMenuHost: ViewModifier {
    @State private var target: StudioMenuTarget?
    @Environment(\.visualsPaused) private var paused

    func body(content: Content) -> some View {
        content
            .environment(\.visualsPaused, paused || target != nil)
            .environment(\.studioMenu, { item in
                UIApplication.shared.endEditing()
                target = item
            })
            .sheet(item: $target) { item in
                switch item {
                case .track(let track, let extras): StudioTrackPanel(track: track, extras: extras)
                case .playlist(let list): StudioListPanel(list: list)
                case .album(let album): StudioAlbumPanel(album: album)
                case .station(let station): StudioStationPanel(station: station)
                }
            }
    }
}

struct StudioListMenuButton: View {
    @Environment(\.studioMenu) private var show
    let list: LibraryPlaylist

    var body: some View {
        StudioButton(symbol: "ellipsis", title: .more) { show?(.playlist(list)) }
    }
}

struct StudioTrackMenuButton: View {
    @Environment(\.studioMenu) private var show
    let track: Track
    var extras = TrackMenuExtras()

    var body: some View {
        StudioButton(symbol: "ellipsis", title: .more) { show?(.track(track, extras)) }
    }
}

private struct StudioHold: ViewModifier {
    @Environment(\.studioMenu) private var show
    @EnvironmentObject private var localization: LocalizationManager
    let target: StudioMenuTarget

    func body(content: Content) -> some View {
        content
            .onLongPressGesture(minimumDuration: 0.45) { show?(target) }
            .accessibilityActions { Button(localization[.more]) { show?(target) } }
    }
}
