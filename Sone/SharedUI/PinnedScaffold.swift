import SwiftUI

/// Common frame of a screen with a title of its own that floats above the content, without a surface below it. At rest
/// the content lies completely below the title. What is scrolled up goes on to the edge of the display and blurs there.
struct PinnedScaffold<Content: View>: View {
    @EnvironmentObject private var localization: LocalizationManager

    @ScaledMetric(relativeTo: .title2) private var settingsHeight: CGFloat = 60
    private let title: String
    private let symbol: String?
    private let onBack: () -> Void
    private let content: Content

    init(title: String, symbol: String? = nil, onBack: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbol = symbol
        self.onBack = onBack
        self.content = content()
    }

    var body: some View {
        ScrollView {
            ScreenStack { content }.background { FeedMomentum() }
        }
        .dismissesKeyboard()
        // The stack begins with this gap.
        .floatingTopBar(height: symbol == nil ? 52 : max(52, settingsHeight)) { bar }
        .clearsBars()
        .tabEntrance()
        .background { AppBackground(allowsVideo: true) }
        .navigationTitle(title)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var bar: some View {
        HStack(spacing: 8) {
            if let symbol { Image(systemName: symbol).foregroundStyle(.tint).accessibilityHidden(true) }
            Text(title)
                .font(symbol == nil ? .headline.weight(ActiveDesign.tokens.titleWeight) : .title2.weight(.bold))
                .multilineTextAlignment(.center)
        }
            .lineLimit(symbol == nil ? 1 : 2)
            .minimumScaleFactor(0.7)
            .accessibilityAddTraits(.isHeader)
            // As much room on both sides as the button takes on one.
            .padding(.horizontal, Metrics.touchTarget + Metrics.margin + Metrics.gap)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // A tap beside the button must not reach a card that is blurred behind the title.
            .background { Color.clear.contentShape(Rectangle()).onTapGesture { UIApplication.shared.endEditing() } }
            .overlay(alignment: .leading) {
                RoundGlassButton(symbolName: "chevron.left", title: localization[.back], iconSize: 17, action: onBack)
                    .padding(.leading, Metrics.margin)
            }
    }
}

/// Lies below a bar that spans the whole width. Matt enough for text while content scrolls behind it.
struct BarBackdrop: View {
    @Environment(\.appDesign) private var design
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    /// The side of the display that the bar belongs to. The line runs along the other one.
    let edge: VerticalEdge

    var body: some View {
        let palette = design.tokens.palette(isDark: colorScheme == .dark)
        Group {
            if reduceTransparency || edge == .bottom {
                palette.surface.color
            } else {
                SurfaceFill(shape: Rectangle(), isDense: true)
            }
        }
        .overlay(alignment: edge == .top ? .bottom : .top) {
            Rectangle().fill(palette.edge).frame(height: design.tokens.lineWidth)
        }
        .accessibilityHidden(true)
    }
}
