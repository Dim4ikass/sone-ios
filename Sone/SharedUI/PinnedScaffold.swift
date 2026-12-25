import SwiftUI

/// Common frame of a screen whose title bar is a surface of the current design. The content begins below the bar and
/// scrolls away behind it, instead of dissolving in the wallpaper like in `ScreenScaffold`.
struct PinnedScaffold<Content: View>: View {
    @EnvironmentObject private var localization: LocalizationManager

    private let title: String
    private let onBack: () -> Void
    private let content: Content

    init(title: String, onBack: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.title = title
        self.onBack = onBack
        self.content = content()
    }

    var body: some View {
        ScrollView {
            ScreenStack { content }
        }
        .dismissesKeyboard()
        .withoutTopEdgeEffect()
        .safeAreaInset(edge: .top, spacing: 0) { bar }
        .clearsBars()
        .tabEntrance()
        .background { AppBackground() }
        .navigationTitle(title)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var bar: some View {
        Text(title)
            .font(.headline.weight(ActiveDesign.tokens.titleWeight))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityAddTraits(.isHeader)
            // As much room on both sides as the button takes on one.
            .padding(.horizontal, Metrics.touchTarget + Metrics.margin)
            .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget)
            .overlay(alignment: .leading) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.tint)
                        .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable(haptic: true))
                .accessibilityLabel(localization[.back])
                .padding(.leading, 4)
            }
            .padding(.bottom, 4)
            .background { BarBackdrop(edge: .top).ignoresSafeArea(edges: .top) }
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
            if reduceTransparency {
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
