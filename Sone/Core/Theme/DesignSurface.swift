import SwiftUI

/// What lies below the content of a surface. Liquid Glass adds its lens on top of it, see `GlassSurface`.
struct SurfaceFill<S: InsettableShape>: View {
    @Environment(\.appDesign) private var design
    @Environment(\.designGlow) private var glow
    @Environment(\.colorScheme) private var colorScheme

    let shape: S
    var isDense = false
    /// Without the glass of iOS 26, a material has to blur what lies below.
    var isFrosted = true

    var body: some View {
        let isDark = colorScheme == .dark
        let palette = design.tokens.palette(isDark: isDark)
        let tone = palette.surface.color.opacity(isDense ? palette.denseOpacity : palette.opacity)
        switch design {
        case .liquidGlass:
            ZStack {
                if isFrosted { shape.fill(isDense ? Material.regular : Material.ultraThin) }
                // A card is only a touch lighter than the wallpaper, a bar has a color of its own.
                shape.fill(isDense ? tone : Color.white.opacity(palette.opacity))
            }
        case .aura:
            ZStack {
                shape.fill(isDense ? Material.regular : Material.ultraThin)
                shape.fill(tone)
                halo(strength: isDark ? 0.42 : 0.34, center: UnitPoint(x: 0.06, y: 0), radius: 0.95)
                halo(strength: isDark ? 0.2 : 0.18, center: UnitPoint(x: 1, y: 1.05), radius: 0.7)
            }
        case .swiss:
            shape.fill(tone)
        case .scrapbook:
            shape.fill(tone)
                .shadow(color: .black.opacity(isDark ? 0.28 : 0.12), radius: 5, y: 2)
        }
    }

    /// Light behind the card. An ellipse, so that it takes the proportions of the card.
    private func halo(strength: Double, center: UnitPoint, radius: CGFloat) -> some View {
        shape.fill(EllipticalGradient(
            colors: [glow.opacity(strength), glow.opacity(strength * 0.38), glow.opacity(0)],
            center: center, startRadiusFraction: 0, endRadiusFraction: radius
        ))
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
            case .liquidGlass, .aura:
                shape.strokeBorder(light(isDark: isDark), lineWidth: isDense ? 1 : tokens.lineWidth)
            case .swiss, .scrapbook:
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
        case .aura:
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay { surface.opacity(isDark ? 0.6 : 0.5) }
                .overlay {
                    EllipticalGradient(
                        colors: [glow.opacity(isDark ? 0.4 : 0.32), glow.opacity(0)],
                        center: .top, startRadiusFraction: 0, endRadiusFraction: 0.6
                    )
                }
        case .swiss, .scrapbook:
            surface
        }
    }
}
