import SwiftUI

extension SmartPlaylist {
    var titleKey: L10nKey {
        switch self {
        case .top: return .smartTop
        case .recent: return .recentlyAdded
        case .forgotten: return .smartForgotten
        }
    }

    /// How the list comes about.
    var hintKey: L10nKey {
        switch self {
        case .top: return .smartTopHint
        case .recent: return .smartRecentHint
        case .forgotten: return .smartForgottenHint
        }
    }

    var symbolName: String {
        switch self {
        case .top: return "chart.bar"
        case .recent: return "clock"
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
        ScreenScaffold(title: localization[list.titleKey]) {
            if let ids = library.smartPlaylists[list] {
                if !ids.isEmpty { header(ids) }
                SongList(
                    ids: ids, symbolName: list.symbolName, orders: [.original, .title, .artist],
                    emptyText: list.hintKey, allowsSwipes: true, allowsShuffle: true
                )
            } else {
                LoadingRows()
            }
        }
        .loadsSmartPlaylists()
    }

    private func header(_ ids: [String]) -> some View {
        HStack(spacing: Metrics.margin) {
            ArtCover(art: library.art(ofSongs: ids)).frame(width: 96, height: 96)
            VStack(alignment: .leading, spacing: 6) {
                Text(localization[list.titleKey]).font(.title3.weight(.bold)).lineLimit(2)
                Text(localization[list.hintKey])
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(String(format: localization[.trackCount], ids.count))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Computes the lists again when something was played, liked, added or downloaded.
private struct SmartPlaylistLoading: ViewModifier {
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.isActiveTab) private var isActiveTab

    private struct Request: Equatable {
        let isActive: Bool
        let revision: Int
        let counts: [Int]
    }

    private var request: Request {
        let data = library.data
        let entries = data.playlists.reduce(0) { $0 + $1.entries.count }
        return Request(
            isActive: isActiveTab, revision: library.historyRevision,
            counts: [data.items.count, data.favorites.count, data.downloads.count, entries]
        )
    }

    func body(content: Content) -> some View {
        content.task(id: request) {
            if isActiveTab { await library.loadSmartPlaylists() }
        }
    }
}

extension View {
    func loadsSmartPlaylists() -> some View { modifier(SmartPlaylistLoading()) }
}
