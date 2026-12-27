import SwiftUI

/// Everything in which the designs differ, except how a surface is filled, see `DesignSurface`.
struct DesignTokens {
    /// Colors of the surfaces for one theme.
    struct Palette {
        /// Below text. Accent colors are made readable on it.
        let surface: RGB
        /// How much of the surface covers the wallpaper: cards, and bars above scrolling content.
        let opacity: Double
        let denseOpacity: Double
        let edge: Color
        /// Controls that lie on a surface.
        let inset: Color
        let insetEdge: Color
    }

    let panelRadius: CGFloat
    let cardRadius: CGFloat
    let coverRadius: CGFloat
    /// Small covers in rows.
    let rowRadius: CGFloat
    /// Nil for capsules and circles.
    let controlRadius: CGFloat?
    /// Height of the progress bar of the player, and whether its ends are square.
    let barHeight: CGFloat
    let hasSquareBars: Bool
    let lineWidth: CGFloat

    /// Rulers with fine marks on the progress bar, the equalizer, the sliders and the sleep timer.
    let hasScales: Bool
    /// A line above every headline.
    let hasRules: Bool
    /// A second, inner line around panels, like the edge of a print.
    let hasPrintFrame: Bool
    /// Every section and every list lies on a card of its own, see `sectionCard`.
    let hasSectionCards: Bool

    let fontDesign: Font.Design?
    let titleWeight: Font.Weight
    let titleTracking: CGFloat
    /// Times and values, always with digits of the same width.
    let clockFont: Font
    let valueFont: Font

    let dark: Palette
    let light: Palette

    func palette(isDark: Bool) -> Palette { isDark ? dark : light }

    // MARK: - Designs

    static let silk = DesignTokens(
        panelRadius: 26, cardRadius: 18, coverRadius: 14, rowRadius: 9, controlRadius: nil,
        barHeight: 5, hasSquareBars: false, lineWidth: 0.65,
        hasScales: false, hasRules: false, hasPrintFrame: false, hasSectionCards: false,
        fontDesign: .serif, titleWeight: .semibold, titleTracking: -0.45,
        clockFont: .caption.weight(.semibold), valueFont: .body.weight(.medium),
        dark: Palette(surface: RGB(0x161B2B), opacity: 0.71, denseOpacity: 0.88, edge: .white.opacity(0.23),
                      inset: .white.opacity(0.1), insetEdge: .white.opacity(0.16)),
        light: Palette(surface: RGB(0xEFF3FE), opacity: 0.71, denseOpacity: 0.89, edge: .black.opacity(0.12),
                       inset: .black.opacity(0.05), insetEdge: .white.opacity(0.6))
    )

    static let neon = DesignTokens(
        panelRadius: 15, cardRadius: 12, coverRadius: 8, rowRadius: 6, controlRadius: 9,
        barHeight: 4, hasSquareBars: true, lineWidth: 0.65,
        hasScales: true, hasRules: false, hasPrintFrame: false, hasSectionCards: true,
        fontDesign: .monospaced, titleWeight: .heavy, titleTracking: -1,
        clockFont: .caption.weight(.semibold), valueFont: .body.weight(.medium),
        dark: Palette(surface: RGB(0x101012), opacity: 0.9, denseOpacity: 0.88, edge: .white.opacity(0.23),
                      inset: .white.opacity(0.1), insetEdge: .white.opacity(0.16)),
        light: Palette(surface: RGB(0xF9F9FA), opacity: 0.9, denseOpacity: 0.89, edge: .black.opacity(0.12),
                       inset: .black.opacity(0.05), insetEdge: .white.opacity(0.6))
    )

    static let aero = DesignTokens(
        panelRadius: 28, cardRadius: 20, coverRadius: 16, rowRadius: 12, controlRadius: nil,
        barHeight: 9, hasSquareBars: false, lineWidth: 1,
        hasScales: false, hasRules: false, hasPrintFrame: false, hasSectionCards: true,
        fontDesign: .rounded, titleWeight: .bold, titleTracking: -0.4,
        clockFont: .caption.weight(.semibold), valueFont: .body.weight(.medium),
        dark: Palette(surface: RGB(0x023856), opacity: 0.62, denseOpacity: 0.88, edge: .white.opacity(0.23),
                      inset: .white.opacity(0.1), insetEdge: .white.opacity(0.16)),
        light: Palette(surface: RGB(0xE1FAFF), opacity: 0.62, denseOpacity: 0.89, edge: .black.opacity(0.12),
                       inset: .black.opacity(0.05), insetEdge: .white.opacity(0.6))
    )

    static let milk = DesignTokens(
        panelRadius: 32, cardRadius: 24, coverRadius: 21, rowRadius: 14, controlRadius: nil,
        barHeight: 7, hasSquareBars: false, lineWidth: 0.65,
        hasScales: false, hasRules: false, hasPrintFrame: false, hasSectionCards: true,
        fontDesign: .rounded, titleWeight: .medium, titleTracking: -0.2,
        clockFont: .caption.weight(.semibold), valueFont: .body.weight(.medium),
        dark: Palette(surface: RGB(0x302C43), opacity: 0.66, denseOpacity: 0.88, edge: .white.opacity(0.23),
                      inset: .white.opacity(0.1), insetEdge: .white.opacity(0.16)),
        light: Palette(surface: RGB(0xFFF8FE), opacity: 0.66, denseOpacity: 0.89, edge: .black.opacity(0.12),
                       inset: .black.opacity(0.05), insetEdge: .white.opacity(0.6))
    )

    static let liquidGlass = DesignTokens(
        panelRadius: 24, cardRadius: 16, coverRadius: 14, rowRadius: 10, controlRadius: nil,
        barHeight: 6, hasSquareBars: false, lineWidth: 0.5,
        hasScales: false, hasRules: false, hasPrintFrame: false, hasSectionCards: false,
        fontDesign: nil, titleWeight: .bold, titleTracking: 0,
        clockFont: .caption.weight(.medium), valueFont: .body.weight(.semibold),
        dark: Palette(
            surface: RGB(0x23262C), opacity: 0.04, denseOpacity: 0.58, edge: .white.opacity(0.2),
            inset: .white.opacity(0.1), insetEdge: .white.opacity(0.1)
        ),
        light: Palette(
            surface: RGB(0xE6E9ED), opacity: 0.12, denseOpacity: 0.62, edge: .black.opacity(0.1),
            inset: .black.opacity(0.06), insetEdge: .black.opacity(0.07)
        )
    )

    /// Like the panels of the desktop app: matt cards with a clear line, and the light of the cover behind them.
    static let aura = DesignTokens(
        panelRadius: 20, cardRadius: 14, coverRadius: 12, rowRadius: 9, controlRadius: 12,
        barHeight: 6, hasSquareBars: false, lineWidth: 1,
        hasScales: true, hasRules: false, hasPrintFrame: false, hasSectionCards: true,
        fontDesign: nil, titleWeight: .semibold, titleTracking: -0.6,
        clockFont: .title3.weight(.semibold), valueFont: .title3.weight(.semibold),
        dark: Palette(
            surface: RGB(0x15161B), opacity: 0.76, denseOpacity: 0.82, edge: .white.opacity(0.15),
            inset: .white.opacity(0.07), insetEdge: .white.opacity(0.1)
        ),
        light: Palette(
            surface: RGB(0xF7F8FA), opacity: 0.8, denseOpacity: 0.84, edge: .black.opacity(0.13),
            inset: .black.opacity(0.045), insetEdge: .black.opacity(0.09)
        )
    )

    static let swiss = DesignTokens(
        panelRadius: 6, cardRadius: 4, coverRadius: 3, rowRadius: 2, controlRadius: 5,
        barHeight: 4, hasSquareBars: true, lineWidth: 1,
        hasScales: false, hasRules: true, hasPrintFrame: false, hasSectionCards: false,
        fontDesign: nil, titleWeight: .heavy, titleTracking: -0.9,
        clockFont: .caption.weight(.bold), valueFont: .body.weight(.bold),
        dark: Palette(
            surface: RGB(0x131314), opacity: 0.94, denseOpacity: 0.98, edge: .white.opacity(0.36),
            inset: .white.opacity(0.06), insetEdge: .white.opacity(0.3)
        ),
        light: Palette(
            surface: RGB(0xFCFCFB), opacity: 0.95, denseOpacity: 0.98, edge: .black.opacity(0.6),
            inset: .black.opacity(0.03), insetEdge: .black.opacity(0.42)
        )
    )

    private static let blockPalette = Palette(
        surface: RGB(0x30251F), opacity: 0.94, denseOpacity: 0.98, edge: .black.opacity(0.9),
        inset: .white.opacity(0.14), insetEdge: .black.opacity(0.7)
    )

    static let blockworld = DesignTokens(
        panelRadius: 1, cardRadius: 1, coverRadius: 1, rowRadius: 1, controlRadius: 1,
        barHeight: 10, hasSquareBars: true, lineWidth: 2,
        hasScales: false, hasRules: false, hasPrintFrame: false, hasSectionCards: false,
        fontDesign: .default, titleWeight: .bold, titleTracking: 0,
        clockFont: .caption.weight(.bold), valueFont: .body.weight(.bold),
        dark: blockPalette, light: blockPalette
    )

    static let scrapbook = DesignTokens(
        panelRadius: 14, cardRadius: 10, coverRadius: 6, rowRadius: 5, controlRadius: 12,
        barHeight: 6, hasSquareBars: false, lineWidth: 1,
        hasScales: false, hasRules: false, hasPrintFrame: true, hasSectionCards: false,
        fontDesign: .serif, titleWeight: .semibold, titleTracking: 0,
        clockFont: .caption.weight(.medium), valueFont: .body.weight(.semibold),
        dark: Palette(
            surface: RGB(0x2C241D), opacity: 0.9, denseOpacity: 0.96, edge: RGB(0xE8CFAE).color.opacity(0.24),
            inset: RGB(0xF3DFC3).color.opacity(0.09), insetEdge: RGB(0xF3DFC3).color.opacity(0.14)
        ),
        light: Palette(
            surface: RGB(0xFBF4E7), opacity: 0.92, denseOpacity: 0.97, edge: RGB(0x7A5534).color.opacity(0.26),
            inset: RGB(0x7A5534).color.opacity(0.08), insetEdge: RGB(0x7A5534).color.opacity(0.16)
        )
    )
}
