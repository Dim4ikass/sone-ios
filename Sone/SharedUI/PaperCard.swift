import SwiftUI

private struct PaperIndexKey: EnvironmentKey {
    static let defaultValue = 0
}

extension EnvironmentValues {
    /// Place of a card in its row or grid. Scrapbook alternates the tilt and the color of the tape with it.
    var paperIndex: Int {
        get { self[PaperIndexKey.self] }
        set { self[PaperIndexKey.self] = newValue }
    }
}

/// Keep stable SwiftUI identities without allocating an enumerated copy of a whole grid.
private struct PrintPositions<Item: Identifiable>: RandomAccessCollection {
    let items: [Item]
    var startIndex: Int { items.startIndex }
    var endIndex: Int { items.endIndex }
    subscript(position: Int) -> Slot { Slot(offset: position, element: items[position]) }

    struct Slot: Identifiable {
        let offset: Int
        let element: Item
        var id: Item.ID { element.id }
    }
}

/// `ForEach` that tells every card its place.
struct PaperForEach<Item: Identifiable, Content: View>: View {
    @Environment(\.appDesign) private var design
    private let items: [Item]
    private let content: (Item) -> Content

    init(_ items: [Item], @ViewBuilder content: @escaping (Item) -> Content) {
        self.items = items
        self.content = content
    }

    var body: some View {
        if design == .scrapbook {
            ForEach(PrintPositions(items: items)) { entry in
                content(entry.element).environment(\.paperIndex, entry.offset)
            }
        } else {
            ForEach(items) { item in content(item) }
        }
    }
}

enum Paper {
    static let padding: CGFloat = 7
    static let cardRadius: CGFloat = 4
    static let pictureRadius: CGFloat = 2
    /// Around the paper, so that the tilt, the tape and the shadow stay inside of the card's own frame.
    static let room = EdgeInsets(top: 9, leading: 5, bottom: 7, trailing: 5)
    static let tapes = [RGB(0xE0B75A), RGB(0x82B09C), RGB(0xD68A72), RGB(0x8FA3CC)]
    static let tilt = [-1.1, 0.8, -0.6, 1.2]
}

/// A tilted print with a strip of tape, only in Scrapbook. Nothing changes in the other designs.
private struct PaperCard: ViewModifier {
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.paperIndex) private var index
    let aligned: Bool

    func body(content: Content) -> some View {
        let isPaper = design == .scrapbook
        // The content stays the same view in every design, so covers keep their state.
        content
            .padding(isPaper ? Paper.padding : 0)
            .background { if isPaper { sheet } }
            .overlay { if isPaper { tape } }
            .rotationEffect(.degrees(isPaper && !aligned ? Paper.tilt[index % Paper.tilt.count] : 0))
            .padding(isPaper ? Paper.room : EdgeInsets())
    }

    private var sheet: some View {
        let isDark = colorScheme == .dark
        let palette = DesignTokens.scrapbook.palette(isDark: isDark)
        let shape = RoundedRectangle(cornerRadius: Paper.cardRadius, style: .continuous)
        return ZStack {
            // Hard, without blur: cheap in long grids.
            shape.fill(isDark ? Color.black.opacity(0.5) : RGB(0x5A3C22).color.opacity(0.26))
                .offset(x: 3, y: 4)
            shape.fill(palette.surface.color)
            shape.strokeBorder(palette.edge, lineWidth: 1)
        }
    }

    private var tape: some View {
        GeometryReader { geometry in
            Rectangle()
                .fill(Paper.tapes[index % Paper.tapes.count].color.opacity(0.86))
                .frame(width: min(66, geometry.size.width * 0.37), height: 12)
                .rotationEffect(.degrees(-2.5))
                .frame(width: geometry.size.width)
                .offset(y: -6)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A handwritten label in the opposite paper tone.
private struct PaperLabel: ViewModifier {
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var scheme

    private var handwriting: Font {
        #if os(iOS)
        return Font.custom("Noteworthy-Bold", size: 20, relativeTo: .title3)
        #else
        return Font.title3.weight(.bold)
        #endif
    }

    func body(content: Content) -> some View {
        let isPaper = design == .scrapbook
        content
            .font(isPaper
                ? handwriting
                : Font.title3.weight(ActiveDesign.tokens.titleWeight))
            .foregroundStyle(isPaper ? AnyShapeStyle(RGB(scheme == .dark ? 0x3A2A1C : 0xF6EBD3).color) : AnyShapeStyle(.primary))
            .padding(.horizontal, isPaper ? 10 : 0)
            .padding(.vertical, isPaper ? 2 : 0)
            .background {
                if isPaper {
                    RoundedRectangle(cornerRadius: Paper.pictureRadius).fill(RGB(scheme == .dark ? 0xF6EBD3 : 0x3A2A1C).color)
                        .rotationEffect(.degrees(-0.6))
                }
            }
    }
}

extension View {
    /// Around a picture and its text.
    func paperCard(aligned: Bool = false) -> some View { modifier(PaperCard(aligned: aligned)) }

    /// The font of a section headline, on a paper label in Scrapbook.
    func sectionLabel() -> some View { modifier(PaperLabel()) }
}
