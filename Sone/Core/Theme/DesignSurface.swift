import SwiftUI

/// What lies below the content of a surface. Liquid Glass adds its lens on top of it, see `GlassSurface`.
struct SurfaceFill<S: InsettableShape>: View {
    @Environment(\.solidSurfaces) private var solidSurfaces
    @Environment(\.appDesign) private var design
    @Environment(\.designGlow) private var glow
    @Environment(\.colorScheme) private var colorScheme

    let shape: S
    var isDense = false
    /// Without the glass of iOS 26, a material has to blur what lies below.
    var isFrosted = true
    /// The card of a list is as high as all of its rows, which may be a hundred displays.
    var isLong = false

    /// Height of the light at the upper edge of a card. Fixed, so that a long list looks like a short panel.
    private static var glowHeight: CGFloat { 140 }

    var body: some View {
        let isDark = colorScheme == .dark
        let palette = design.tokens.palette(isDark: isDark)
        let tone = palette.surface.color.opacity(isDense ? palette.denseOpacity : palette.opacity)
        if solidSurfaces {
            shape.fill(palette.surface.color)
        } else {
            switch design {
            case .liquidGlass:
                ZStack {
                    if isFrosted { shape.fill(isDense ? Material.regular : Material.ultraThin) }
                    // A card is only a touch lighter than the wallpaper, a bar has a color of its own.
                    shape.fill(isDense ? tone : Color.white.opacity(palette.opacity))
                }
            case .neon:
                shape.fill(tone)
            case .silk, .milk, .aero:
                ZStack {
                    if isDense && isFrosted && !isLong { shape.fill(Material.ultraThin) }
                    shape.fill(tone)
                    if design == .aero {
                        shape.fill(LinearGradient(stops: [
                            .init(color: .white.opacity(isDark ? 0.17 : 0.48), location: 0),
                            .init(color: .white.opacity(0.04), location: 0.32),
                            .init(color: .clear, location: 0.6),
                            .init(color: RGB(0x5DDDF5).color.opacity(0.08), location: 1)
                        ], startPoint: .top, endPoint: .bottom))
                    } else {
                        shape.fill(LinearGradient(colors: [.white.opacity(design == .milk ? 0.19 : 0.09),
                                                            .clear, glow.opacity(0.09)],
                                                  startPoint: UnitPoint(x: 0, y: 0), endPoint: UnitPoint(x: 1, y: 1)))
                    }
                }
            case .aura:
                ZStack(alignment: .top) {
                    // Only the few bars above scrolling content blur it. A card is matt enough without, and cheap to scroll.
                    if isDense { shape.fill(Material.regular) }
                    shape.fill(tone)
                    glowing(isDark: isDark).frame(maxHeight: Self.glowHeight)
                }
                .clipShape(shape)
            case .blockworld:
                BlockPanel().clipShape(shape)
            case .swiss:
                shape.fill(tone)
            case .scrapbook:
                if isLong {
                    shape.fill(tone).background { DrawnShadow(shape: shape, strength: isDark ? 0.28 : 0.12) }
                } else {
                    shape.fill(tone)
                        .shadow(color: .black.opacity(isDark ? 0.28 : 0.12), radius: 5, y: 2)
                }
            }
        }
    }

    /// The accent color shines softly through the upper left corner. An ellipse takes the proportions of the card.
    private func glowing(isDark: Bool) -> some View {
        let strength = (isDark ? 0.24 : 0.18) * (isDense ? 0.7 : 1)
        return EllipticalGradient(
            colors: [glow.opacity(strength), glow.opacity(strength * 0.36), glow.opacity(0)],
            center: UnitPoint(x: 0, y: 0), startRadiusFraction: 0, endRadiusFraction: 1
        )
    }
}

/// Brushed silver surround and blue inset shared by the Aero transport and navigation.
struct AeroChrome<S: InsettableShape>: View {
    let shape: S
    var selected = false

    var body: some View {
        let colors = selected
            ? [RGB(0x507BB7).color, RGB(0x143972).color, RGB(0x2875A8).color]
            : [Color.white, RGB(0xDCEAFB).color, RGB(0xA6BFE4).color]
        shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .overlay {
                shape.strokeBorder(RGB(0x244D86).color.opacity(0.64), lineWidth: 1)
                shape.strokeBorder(Color.white.opacity(selected ? 0.38 : 0.78), lineWidth: 1).padding(1)
            }
            .shadow(color: RGB(0x092758).color.opacity(0.28), radius: 2, y: 1)
            .allowsHitTesting(false)
    }
}

/// Looks like the shadow of a print, but is made of four lines. A real one would have to be blurred over the whole height
/// of a list, with every frame of the scrolling.
private struct DrawnShadow<S: InsettableShape>: View {
    let shape: S
    let strength: Double

    private static var line: CGFloat { 1.25 }
    /// Parts of the full strength, from the edge outwards.
    private static var falloff: [Double] { [0.4, 0.22, 0.1, 0.03] }

    var body: some View {
        ZStack {
            ForEach(Self.falloff.indices, id: \.self) { index in
                shape
                    .inset(by: -Self.line * CGFloat(index + 1))
                    .strokeBorder(Color.black.opacity(strength * Self.falloff[index]), lineWidth: Self.line)
            }
        }
        .offset(y: 2)
        .allowsHitTesting(false)
    }
}

/// The line around a surface.
struct SurfaceEdge<S: InsettableShape>: View {
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var colorScheme

    let shape: S
    var isDense = false

    var body: some View {
        let isDark = colorScheme == .dark
        let tokens = design.tokens
        Group {
            switch design {
            case .liquidGlass, .neon:
                EmptyView()
            case .milk, .silk, .aero:
                shape.strokeBorder(light(isDark: isDark), lineWidth: isDense ? 1 : tokens.lineWidth)
            case .aura, .swiss, .scrapbook, .blockworld:
                shape.strokeBorder(tokens.palette(isDark: isDark).edge, lineWidth: tokens.lineWidth)
            }
        }
        .allowsHitTesting(false)
    }

    /// Light catches the upper edge, fades out towards the middle and comes back a little at the lower one.
    private func light(isDark: Bool) -> LinearGradient {
        let strength = isDense ? 1 : 0.7
        return LinearGradient(
            stops: [
                Gradient.Stop(color: .white.opacity((isDark ? 0.46 : 1) * strength), location: 0),
                Gradient.Stop(color: .white.opacity((isDark ? 0.1 : 0.4) * strength), location: 0.45),
                // White cannot be seen on a light picture, so the lower edge of the light theme is a fine shade.
                Gradient.Stop(color: isDark ? .white.opacity(0.2 * strength) : .black.opacity(0.1 * strength), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// The inner line of a print around panels. Nothing in the other designs.
struct PrintFrame: View {
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var colorScheme

    private static let distance: CGFloat = 4

    var body: some View {
        let tokens = design.tokens
        if tokens.hasPrintFrame {
            RoundedRectangle(cornerRadius: max(2, tokens.panelRadius - Self.distance), style: .continuous)
                .strokeBorder(tokens.palette(isDark: colorScheme == .dark).edge.opacity(0.5), lineWidth: 0.5)
                .padding(Self.distance)
                .allowsHitTesting(false)
        }
    }
}

/// Background of the sheets.
struct SheetBackdrop: View {
    @Environment(\.appDesign) private var design
    @Environment(\.designGlow) private var glow
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let surface = design.tokens.palette(isDark: isDark).surface.color
        switch design {
        case .liquidGlass:
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay { surface.opacity(isDark ? 0.4 : 0.35) }
        case .aura, .silk, .milk, .aero:
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay { surface.opacity(isDark ? 0.6 : 0.5) }
                .overlay {
                    EllipticalGradient(
                        colors: [glow.opacity(isDark ? 0.4 : 0.32), glow.opacity(0)],
                        center: .top, startRadiusFraction: 0, endRadiusFraction: 0.6
                    )
                }
        case .neon, .swiss, .scrapbook, .blockworld:
            surface
        }
    }
}
