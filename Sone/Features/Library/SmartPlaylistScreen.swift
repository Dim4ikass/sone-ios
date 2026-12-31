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
            header: { if let ids, !ids.isEmpty { header(ids) } },
            menuItems: { EmptyView() }
        )
        .loadsSmartPlaylists()
    }

    private func header(_ ids: [String]) -> some View {
        HStack(spacing: Metrics.margin) {
            SmartArtwork(list: list).frame(width: 96, height: 96)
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

/// A miniature chart or the grooves of an old record. Both keep their
/// identity while listening history is loading or still empty.
struct SmartArtwork: View {
    let list: SmartPlaylist

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let top = list == .top
            ZStack {
                LinearGradient(colors: top ? [RGB(0x5426A0).color, RGB(0xF25778).color] :
                    [RGB(0x0B414E).color, RGB(0x409F94).color], startPoint: UnitPoint(x: 0, y: 0), endPoint: UnitPoint(x: 1, y: 1))
                if top {
                    HStack(alignment: .bottom, spacing: side * 0.045) {
                        ForEach(0..<5, id: \.self) { i in
                            let heights: [CGFloat] = [0.17, 0.31, 0.48, 0.34, 0.62]
                            Capsule().fill(Color.white.opacity(0.65 + Double(i) * 0.08))
                                .frame(width: side * 0.09, height: side * heights[i])
                        }
                    }
                } else {
                    ForEach(0..<4, id: \.self) { i in
                        Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: side * 0.012)
                            .padding(side * (0.08 + CGFloat(i) * 0.045))
                    }
                    Image(systemName: "clock.arrow.circlepath").font(.system(size: side * 0.38, weight: .medium))
                        .foregroundStyle(Color.white)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: side * 0.075))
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
