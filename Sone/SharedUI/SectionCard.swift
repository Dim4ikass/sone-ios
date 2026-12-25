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

/// See `sectionCard`.
private struct SectionCard: ViewModifier {
    @Environment(\.isInCard) private var isInCard

    let isShown: Bool
    let isList: Bool
    let verticalPadding: CGFloat

    func body(content: Content) -> some View {
        let isCard = isShown && !isInCard && ActiveDesign.tokens.hasSectionCards
        // The views stay the same in every design, so a list keeps its state when the design changes.
        content
            .padding(.horizontal, isCard ? Metrics.cardPadding : 0)
            .padding(.vertical, isCard ? verticalPadding : 0)
            .environment(\.isInCard, isInCard || isCard)
            .background { if isCard { CardSurface(isList: isList) } }
    }
}

private struct CardSurface: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var colorScheme

    let isList: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous)
        ZStack {
            if reduceTransparency {
                shape.fill(design.tokens.palette(isDark: colorScheme == .dark).surface.color)
            } else {
                SurfaceFill(shape: shape, isLong: isList)
            }
            SurfaceEdge(shape: shape)
        }
    }
}

extension View {
    /// Lays a section or a list on a matt card in the designs that order a screen by cards. Nothing in the others, and
    /// nothing inside of another card.
    func sectionCard(isShown: Bool = true, verticalPadding: CGFloat = Metrics.cardPadding) -> some View {
        modifier(SectionCard(isShown: isShown, isList: false, verticalPadding: verticalPadding))
    }

    /// The same for the rows of a list, which bring some room of their own.
    func listCard(isShown: Bool = true) -> some View {
        modifier(SectionCard(isShown: isShown, isList: true, verticalPadding: 8))
    }
}
