import SwiftUI

private struct IsInCardKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True below a card. A surface in it is only a tint then, and a section in it draws no card of its own.
    var isInCard: Bool {
        get { self[IsInCardKey.self] }
        set { self[IsInCardKey.self] = newValue }
    }
}

/// See `listCard`.
private struct SectionCard: ViewModifier {
    @Environment(\.isInCard) private var isInCard

    let isShown: Bool

    func body(content: Content) -> some View {
        let isCard = isShown && !isInCard && ActiveDesign.tokens.hasSectionCards
        // The views stay the same in every design, so a list keeps its state when the design changes.
        content
            .padding(.horizontal, isCard ? Metrics.cardPadding : 0)
            .padding(.vertical, isCard ? 8 : 0)
            .environment(\.isInCard, isInCard || isCard)
            .background { if isCard { CardSurface() } }
    }
}

private struct CardSurface: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var colorScheme


    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous)
        ZStack {
            if reduceTransparency {
                shape.fill(design.tokens.palette(isDark: colorScheme == .dark).surface.color)
            } else {
                SurfaceFill(shape: shape, isLong: true)
            }
            SurfaceEdge(shape: shape)
        }
    }
}

extension View {
    /// Only continuous lists need a shared backing. Shelves already have individual cards.
    func listCard(isShown: Bool = true) -> some View {
        modifier(SectionCard(isShown: isShown))
    }
}
