import SwiftUI

extension SmartPlaylist {
    var titleKey: L10nKey {
        switch self {
        case .top: return .smartTop
        case .forgotten: return .smartForgotten
        }
    }

    /// How the list comes about.
    var hintKey: L10nKey {
        switch self {
        case .top: return .smartTopHint
        case .forgotten: return .smartForgottenHint
        }
    }

    var symbolName: String {
        switch self {
        case .top: return "chart.bar"
        case .forgotten: return "hourglass"
        }
    }
}

/// The songs of a computed playlist, best first.
struct SmartPlaylistScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let list: SmartPlaylist

    var body: some View {
        let ids = library.smartPlaylists[list]
        SongCollectionScreen(
            title: localization[list.titleKey], ids: ids ?? [], isLoading: ids == nil, symbolName: list.symbolName,
            orders: [.original, .title, .artist], emptyText: list.hintKey, allowsSwipes: true,
            header: { header(ids) },
            menuItems: { EmptyView() }
        )
        .loadsSmartPlaylists()
    }

    private func header(_ ids: [String]?) -> some View {
        HStack(spacing: Metrics.margin) {
            SmartArtwork(list: list).frame(width: 96, height: 96)
            VStack(alignment: .leading, spacing: 6) {
                Text(localization[list.titleKey]).font(.title3.weight(.bold)).lineLimit(2)
                Text(localization[list.hintKey])
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(String(format: localization[.trackCount], ids?.count ?? 0))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .opacity(ids == nil ? 0 : 1)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Reuse the same artwork on the shelf and detail page, including Studio.
struct SmartArtwork: View {
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.appDesign) private var design
    let list: SmartPlaylist

    private var art: CoverArt {
        let ids = library.smartPlaylists[list] ?? []
        let art = library.art(ofSongs: ids.prefix(40))
        return list == .top ? art : CoverArt(art.tracks.first)
    }

    var body: some View {
        let cover = art
        let radius: CGFloat = design == .blockworld ? 0 : Metrics.coverRadius
        Group {
            if library.smartPlaylists[list] == nil {
                CoverSkeleton().clipShape(RoundedRectangle(cornerRadius: radius))
            } else if cover.tracks.first?.coverKey != nil {
                ArtCover(art: cover, cornerRadius: radius, size: .card)
            } else {
                WallpaperView(showsMotion: false)
                    .overlay {
                        Image(systemName: list.symbolName)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(9)
                            .background(Color.black.opacity(0.64), in: Circle())
                    }
                    .clipShape(RoundedRectangle(cornerRadius: radius))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Computes the lists again when something was played, liked, added or downloaded.
private struct SmartPlaylistLoading: ViewModifier {
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.isActiveTab) private var isActiveTab

    private struct Request: Equatable {
        let isActive: Bool
        let counts: [Int]
    }

    private var request: Request {
        let data = library.data
        let entries = data.playlists.reduce(0) { $0 + $1.entries.count }
        return Request(
            isActive: isActiveTab,
            counts: [data.items.count, data.favorites.count, data.downloads.count, entries]
        )
    }

    func body(content: Content) -> some View {
        content.historyTask(id: request) {
            if isActiveTab { await library.loadSmartPlaylists() }
        }
    }
}

extension View {
    func loadsSmartPlaylists() -> some View { modifier(SmartPlaylistLoading()) }
}
