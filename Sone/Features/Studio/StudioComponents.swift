import SwiftUI

enum Studio {
    static let background = RGB(0x121212).color
    static let surface = RGB(0x292929).color
    static let badge = RGB(0x303030).color
    static let secondary = RGB(0xB3B3B3).color
    static let green = RGB(0x1ED760).color
    static let margin: CGFloat = 16
    static let radius: CGFloat = 4
    static let target: CGFloat = 48

    /// Only the first 48 points of a pull and the 250-point artwork collapse affect the hero.
    static func heroOffset(_ y: CGFloat) -> CGFloat {
        min(250, max(-48, y))
    }
}

struct StudioIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 22, weight: .medium))
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
    }
}

struct StudioCover: View {
    let track: Track
    var size = CoverImageCache.Size.row
    var deferLoading = false

    var body: some View {
        CoverView(track: track, cornerRadius: 0, size: size, deferLoading: deferLoading)
            .clipShape(RoundedRectangle(cornerRadius: Studio.radius))
    }
}

struct StudioButton: View {
    @EnvironmentObject private var localization: LocalizationManager
    let symbol: String
    let title: L10nKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            StudioIcon(symbol: symbol)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(localization[title])
    }
}

/// A quiet tint from the existing artwork sample. Luminance stays low enough for white labels.
enum StudioPalette {
    static func color(_ tones: CoverTones?, at lightness: Double) -> Color {
        let sample = (tones ?? .graphite).midtone
        return LCH(lightness, min(0.09, sample.chroma * 0.62), sample.hue).rgb.color
    }
}

/// Only detail and player actions stay pinned. Tab headings and filters travel with the feed.
struct StudioScroll<Header: View, Content: View>: View {
    enum Placement { case tab, scrolling, navigation, player }
    let jump: Int
    let placement: Placement
    let compactPlayer: Bool
    let onOffset: ((CGFloat) -> Void)?
    let header: Header
    let content: Content

    init(jump: Int = 0, placement: Placement = .scrolling, compactPlayer: Bool = false, onOffset: ((CGFloat) -> Void)? = nil,
         @ViewBuilder header: () -> Header, @ViewBuilder content: () -> Content) {
        self.jump = jump
        self.placement = placement
        self.compactPlayer = compactPlayer
        self.onOffset = onOffset
        self.header = header()
        self.content = content()
    }

    var body: some View {
        ScrollViewReader { reader in
            Group {
                switch placement {
                case .tab:
                    TabScroll(header: row, content: content)
                case .scrolling:
                    scroll.sheetScrollEdges().clearsBars()
                case .player:
                    scroll.playerTopBar(compact: compactPlayer) { row }.clearsBars()
                case .navigation:
                    // This destination owns the only back button. NavigationStack still owns the edge gesture.
                    scroll.floatingTopBar { row }.clearsBars()
                        .toolbar(.hidden, for: .navigationBar)
                }
            }
            .onChange(of: jump) { _, _ in reader.scrollTo(ScrollHeader.start, anchor: .top) }
        }
    }

    private var row: some View {
        header.frame(maxWidth: .infinity, minHeight: Studio.target)
    }

    @ViewBuilder private var scroll: some View {
        if let onOffset {
            list.onScrollGeometryChange(for: CGFloat.self) { geometry in
                Studio.heroOffset(geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, y in onOffset(y) }
        } else {
            list
        }
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: 0).id(ScrollHeader.start)
                if placement == .scrolling { row }
                content
            }
            .background { FeedMomentum() }
        }
    }
}
