import SwiftUI

/// Equal cells with a glass lens over the chosen one. A tap chooses at once. A finger that moves along the bar takes
/// the lens with it and chooses when it is lifted.
struct LensBar<Item: Hashable, Cell: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let items: [Item]
    private let selection: Item?
    private let height: CGFloat
    private let lean: CGFloat
    private let isNavigation: Bool
    private let isEnabled: (Item) -> Bool
    private let onSelect: (Item) -> Void
    private let cell: (Item, Bool) -> Cell

    /// Middle of the lens under the finger, in cells. Nil while no finger moves it.
    @State private var hold: CGFloat?
    /// The lens stays at its last place while it fades out of a bar without a selection.
    @State private var lastPlace: CGFloat = 0
    @State private var width: CGFloat = 0
    @State private var dropCount = 0

    private static var padding: CGFloat { 4 }
    private var verticalInset: CGFloat { min(Self.padding, max(0, (height - Metrics.touchTarget) / 2)) }

    /// - Parameters:
    ///   - selection: Nil for a bar of buttons. Their lens shows only under a moving finger.
    ///   - lean: How far the lens is away from the selection, in cells, because something else moves it.
    ///   - cell: The content of a cell. The second value tells whether the lens lies over it.
    init(
        items: [Item], selection: Item?, height: CGFloat, lean: CGFloat = 0,
        isNavigation: Bool = false,
        isEnabled: @escaping (Item) -> Bool = { _ in true }, onSelect: @escaping (Item) -> Void,
        @ViewBuilder cell: @escaping (Item, Bool) -> Cell
    ) {
        self.items = items
        self.selection = selection
        self.height = height
        self.lean = lean
        self.isNavigation = isNavigation
        self.isEnabled = isEnabled
        self.onSelect = onSelect
        self.cell = cell
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.self) { item in
                Button { onSelect(item) } label: {
                    cell(item, item == marked)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle(spring: isNavigation ? Motion.tabPress : Motion.snappy))
                .disabled(!isEnabled(item))
                .accessibilityAddTraits(item == selection ? .isSelected : [])
            }
        }
        .background(alignment: .leading) { lens }
        .onGeometryChange(for: CGFloat.self) { geometry in
            geometry.size.width
        } action: { newWidth in
            width = newWidth
        }
        // Keep the lens inset, but let the buttons use the full height of compact controls.
        .padding(.horizontal, Self.padding)
        .padding(.vertical, verticalInset)
        .frame(height: height)
        .contentShape(ControlShape())
        .gesture(DirectionalPan(axis: .horizontal, isExclusive: true, onChange: follow, onEnd: drop))
        .sensoryFeedback(.selection, trigger: marked) { _, new in hold != nil && new != nil }
        .sensoryFeedback(.impact(weight: .light), trigger: dropCount)
        .accessibilityElement(children: .contain)
    }

    private var lens: some View {
        let isHeld = hold != nil
        return Lens(isHeld: isHeld, padding: Self.padding, isNavigation: isNavigation)
            .padding(.vertical, Self.padding - verticalInset)
            .frame(width: cellWidth)
            .scaleEffect(isHeld && !reduceMotion ? 1.1 : 1)
            .offset(x: (hold ?? selectedPlace.map { $0 + lean } ?? lastPlace) * cellWidth)
            .opacity(isHeld || selection != nil ? 1 : 0)
            .animation(reduceMotion ? nil : (isNavigation ? Motion.tab : Motion.snappy), value: selection)
            .allowsHitTesting(false)
    }

    private var cellWidth: CGFloat { items.isEmpty ? 0 : width / CGFloat(items.count) }

    private var selectedPlace: CGFloat? {
        selection.flatMap { items.firstIndex(of: $0) }.map { CGFloat($0) }
    }

    /// The item that would be chosen if the finger was lifted now, otherwise the selection.
    private var marked: Item? {
        guard let hold, !items.isEmpty else { return selection }
        return items[min(items.count - 1, max(0, Int(hold.rounded())))]
    }

    // MARK: - Finger

    private func follow(_ value: PanValue) {
        guard cellWidth > 0 else { return }
        let place = (value.location.x - Self.padding) / cellWidth - 0.5
        let last = CGFloat(items.count - 1)
        // At the ends it gives way a little instead of stopping hard.
        let soft = place < 0 ? place * 0.12 : place > last ? last + (place - last) * 0.12 : place
        if hold == nil { lastPlace = soft }
        withAnimation(reduceMotion ? nil : Motion.follow) {
            hold = soft
            lastPlace = soft
        }
    }

    private func drop(_ value: PanValue?) {
        let item = value == nil ? nil : marked
        withAnimation(reduceMotion ? nil : (isNavigation ? Motion.tab : Motion.bouncy)) { hold = nil }
        guard let item, isEnabled(item) else { return }
        dropCount += 1
        // Choosing the current item again is a tap, not a movement.
        if item != selection { onSelect(item) }
    }
}

/// The mark below the chosen cell in the current design.
private struct Lens: View {
    @Environment(\.appDesign) private var design
    @Environment(\.designGlow) private var glow
    @Environment(\.colorScheme) private var colorScheme

    let isHeld: Bool
    /// Distance to the edge of the bar.
    let padding: CGFloat
    let isNavigation: Bool

    var body: some View {
        let isDark = colorScheme == .dark
        let shape = ControlShape(design, padding: padding)
        switch design {
        case .liquidGlass where isNavigation:
            shape.fill(Color.primary.opacity(isHeld ? 0.19 : 0.12))
        case .liquidGlass:
            GlassLens(isHeld: isHeld)
        case .neon:
            shape.fill(glow.opacity(isHeld ? 0.23 : 0.14))
        case .aero where isNavigation:
            AeroChrome(shape: shape, selected: true)
        case .aero:
            shape.fill(LinearGradient(
                colors: [.white.opacity(isHeld ? 0.6 : 0.4), glow.opacity(0.16), glow.opacity(0.38)],
                startPoint: .top, endPoint: .bottom
            ))
            .overlay { shape.strokeBorder(Color.white.opacity(0.78), lineWidth: 1) }
        case .milk:
            shape.fill(Color.white.opacity(isDark ? 0.22 : 0.68))
                .overlay { shape.strokeBorder(Color.white.opacity(0.7), lineWidth: 1) }
                .shadow(color: .black.opacity(isHeld ? 0.17 : 0.08), radius: 5, y: 2)
        case .silk, .aura:
            shape
                .fill(Color.white.opacity(isDark ? 0.1 : 0.72))
                .overlay { shape.fill(glow.opacity(isHeld ? 0.34 : 0.24)) }
                .overlay { shape.strokeBorder(glow.opacity(0.6), lineWidth: 0.5) }
        case .swiss:
            shape
                .fill(Color.primary.opacity(isHeld ? 0.2 : 0.12))
                .overlay { shape.strokeBorder(Color.primary.opacity(0.7), lineWidth: 1) }
        case .blockworld:
            shape.fill(glow.opacity(isHeld ? 0.5 : 0.3))
                .overlay { shape.strokeBorder(glow, lineWidth: 2) }
        case .scrapbook:
            shape
                .fill(isDark ? RGB(0x4A3C30).color : RGB(0xFFFDF8).color)
                .overlay { shape.strokeBorder(design.tokens.palette(isDark: isDark).edge, lineWidth: 1) }
                .shadow(color: .black.opacity(isHeld ? 0.2 : 0.1), radius: isHeld ? 6 : 2, y: 1)
        }
    }
}

/// Drawn instead of real glass, because glass must not lie on glass.
private struct GlassLens: View {
    @Environment(\.colorScheme) private var colorScheme

    let isHeld: Bool

    var body: some View {
        let isDark = colorScheme == .dark
        Capsule()
            .fill(Color.white.opacity(isDark ? (isHeld ? 0.12 : 0.17) : (isHeld ? 0.5 : 0.78)))
            // Without it a white lens would have no end on a white picture.
            .overlay { Capsule().strokeBorder(Color.black.opacity(isDark ? 0 : 0.08), lineWidth: 0.5) }
            .overlay {
                // Light gathers at the upper edge and a little at the lower one.
                Capsule().strokeBorder(
                    LinearGradient(
                        stops: [
                            Gradient.Stop(color: .white.opacity(isDark ? 0.55 : 0.95), location: 0),
                            Gradient.Stop(color: .white.opacity(0.08), location: 0.5),
                            Gradient.Stop(color: .white.opacity(isDark ? 0.3 : 0.7), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
                .opacity(isHeld ? 1 : 0.55)
            }
            .shadow(color: .black.opacity(isHeld ? (isDark ? 0.12 : 0.18) : 0), radius: 8, y: 3)
    }
}

/// Replaces the segmented picker on panels: one choice out of a few short words.
struct LensPicker<Item: Hashable>: View {
    let title: String
    @Binding var selection: Item
    let items: [Item]
    let name: (Item) -> String

    var body: some View {
        LensBar(items: items, selection: selection, height: Metrics.touchTarget, onSelect: { selection = $0 }) { item, isMarked in
            Text(name(item))
                .font(.subheadline.weight(isMarked ? .semibold : .medium))
                .foregroundStyle(isMarked ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 6)
        }
        .insetSurface(in: ControlShape())
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityLabel(title)
    }
}
