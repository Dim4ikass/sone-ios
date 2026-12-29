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

    static func collapse(_ y: CGFloat, by distance: CGFloat) -> CGFloat {
        min(distance, max(0, y))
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

/// One measured row. The filter starts at full strength on the first pixel of underlap.
struct StudioScroll<Header: View, Content: View>: View {
    @State private var height = Studio.target
    @State private var scrolled = false
    @State private var travel: CGFloat = 0
    let jump: Int
    let collapse: CGFloat
    let onOffset: ((CGFloat) -> Void)?
    let header: Header
    let content: Content

    init(jump: Int = 0, collapse: CGFloat = 0, onOffset: ((CGFloat) -> Void)? = nil,
         @ViewBuilder header: () -> Header, @ViewBuilder content: () -> Content) {
        self.jump = jump
        self.collapse = collapse
        self.onOffset = onOffset
        self.header = header()
        self.content = content()
    }

    var body: some View {
        ScrollViewReader { reader in
            scroll
                .safeAreaPadding(.top, height)
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    let y = geometry.contentOffset.y + geometry.contentInsets.top
                    // The two hero pages only consume a 48 pt pull or a 250 pt collapse.
                    // Stop delivering geometry changes to SwiftUI on long track lists.
                    return onOffset == nil ? min(max(1, collapse), max(0, y)) : min(250, max(-48, y))
                } action: { _, y in
                    if scrolled != (y > 0) { scrolled = y > 0 }
                    let shift = Studio.collapse(y, by: collapse)
                    if travel != shift { travel = shift }
                    onOffset?(y)
                }
                .overlay(alignment: .top) {
                    header
                        .frame(maxWidth: .infinity, minHeight: Studio.target)
                        .fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                        .offset(y: -travel)
                        .frame(height: collapse > 0 ? max(Studio.target, height - travel) : nil, alignment: .top)
                        .clipped()
                        .background { if scrolled { HeaderBlur(tint: Studio.background) } }
                }
                .onChange(of: jump) { _, _ in reader.scrollTo("studio.top", anchor: .top) }
        }
    }

    @ViewBuilder private var scroll: some View {
        let list = ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: 0).id("studio.top")
                content
            }
            .background { FeedMomentum() }
        }
        list.withoutNativeTopEdge()
    }
}
