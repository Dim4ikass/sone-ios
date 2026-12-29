import SwiftUI

/// Color of the surfaces that carry text. In the dark theme they stand out by being lighter, not by a shadow.
enum SurfaceTone {
    static func rgb(isDark: Bool) -> RGB { ActiveDesign.tokens.palette(isDark: isDark).surface }
}

/// The surface of the current design. For Liquid Glass that is the glass of iOS 26 and frosted material on iOS 18, both
/// with a hairline that catches the light. Do not nest glass in glass: use `insetSurface` inside of panels.
private struct GlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    let isInteractive: Bool
    /// For bars above scrolling content: matt enough for small text on any picture.
    let isDense: Bool
    /// Tall panels use drawn shadows instead of a full-height blur pass in Scrapbook.
    let isLong: Bool
    let showsPrintFrame: Bool

    @Environment(\.appDesign) private var design
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isInCard) private var isInCard

    /// On a card of the section a second one would only be a frame in a frame.
    private var isTint: Bool { isInCard && !isDense && design.tokens.hasSectionCards }

    func body(content: Content) -> some View {
        // Sections in this surface need no card of their own.
        surface(content.environment(\.isInCard, isInCard || !isDense))
    }

    @ViewBuilder
    private func surface(_ content: some View) -> some View {
        if reduceTransparency {
            content
                .background(solid, in: shape)
                .overlay {
                    shape.strokeBorder(Color.primary.opacity(0.2), lineWidth: 1).allowsHitTesting(false)
                    if showsPrintFrame && design.tokens.hasPrintFrame { PrintFrame() }
                }
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26, *) {
                if design == .liquidGlass {
                    content
                        .background { fill(isFrosted: false) }
                        .overlay { edge }
                        .glassEffect(.regular.interactive(isInteractive), in: shape)
                        .transition(.identity)
                } else {
                    content
                        .background { fill(isFrosted: false) }
                        .overlay { edge }
                        .transition(.identity)
                }
            } else {
                frosted(content)
            }
            #else
            frosted(content)
            #endif
        }
    }

    private func frosted(_ content: some View) -> some View {
        content
            .background { fill(isFrosted: true) }
            .overlay { edge }
    }

    @ViewBuilder
    private func fill(isFrosted: Bool) -> some View {
        if isTint {
            shape.fill(design.tokens.palette(isDark: colorScheme == .dark).inset)
        } else {
            SurfaceFill(shape: shape, isDense: isDense, isFrosted: isFrosted, isLong: isLong)
        }
    }

    @ViewBuilder
    private var edge: some View {
        if isTint {
            shape.strokeBorder(design.tokens.palette(isDark: colorScheme == .dark).insetEdge, lineWidth: design.tokens.lineWidth)
                .allowsHitTesting(false)
        } else {
            SurfaceEdge(shape: shape, isDense: isDense)
        }
        if showsPrintFrame && design.tokens.hasPrintFrame {
            PrintFrame()
        }
    }

    private var solid: Color {
        guard design != .liquidGlass else { return Color(uiColor: .secondarySystemBackground) }
        return design.tokens.palette(isDark: colorScheme == .dark).surface.color
    }
}

/// Floating bottom controls keep their own colors and outlines on both OS
/// versions. They must never sample the scrolling content underneath.
private struct BottomBarFill<S: InsettableShape>: View {
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduced
    let shape: S

    var body: some View {
        if design == .liquidGlass {
            let palette = design.tokens.palette(isDark: scheme == .dark)
            shape.fill(palette.surface.color.opacity(reduced ? 1 : 0.93))
                .overlay { shape.strokeBorder(palette.edge, lineWidth: design.tokens.lineWidth) }
        } else {
            SurfaceFill(shape: shape, isDense: true, isFrosted: false)
                .overlay { SurfaceEdge(shape: shape, isDense: true) }
        }
    }
}

/// Flat tint with a hairline, for controls that already sit on glass.
private struct InsetSurface<S: InsettableShape>: ViewModifier {
    let shape: S

    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let palette = design.tokens.palette(isDark: colorScheme == .dark)
        content
            .background(palette.inset, in: shape)
            .overlay {
                shape
                    .strokeBorder(palette.insetEdge, lineWidth: design.tokens.lineWidth)
                    .allowsHitTesting(false)
            }
    }
}
/// Glass shapes that lie close together. On iOS 26 they are drawn in one pass and flow into each other.
/// Non-glass designs bypass `GlassEffectContainer` completely.
struct GlassGroup<Content: View>: View {
    @Environment(\.appDesign) private var design

    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *), design == .liquidGlass {
            GlassEffectContainer(spacing: spacing, content: content)
                .transition(.identity)
        } else {
            content()
                .transition(.identity)
        }
        #else
        content()
        #endif
    }
}

/// A sheet that lets the screen below shine through, the same at every height. The glass of iOS 26 turns into a solid
/// gray as soon as a sheet grows, for example above the keyboard, so the background is always this one.
private struct GlassSheet: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        // A sheet that was opened from a card takes over its environment, but it lies on none.
        let content = content.environment(\.isInCard, false)
        if reduceTransparency {
            content
        } else {
            content.presentationBackground { SheetBackdrop() }
        }
    }
}

extension View {
    func glassSheet() -> some View { environment(\.barHeight, 0).modifier(GlassSheet()) }

    /// - Parameter isDense: For bars that float above scrolling content.
    func glassSurface<S: InsettableShape>(in shape: S, interactive: Bool = false, isDense: Bool = false) -> some View {
        modifier(GlassSurface(shape: shape, isInteractive: interactive, isDense: isDense, isLong: false, showsPrintFrame: false))
    }

    /// Glass panel with the standard corner radius.
    func glassPanel(isDense: Bool = false, isLong: Bool = false) -> some View {
        modifier(GlassSurface(
            shape: RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous),
            isInteractive: false,
            isDense: isDense,
            isLong: isLong,
            showsPrintFrame: !isDense
        ))
    }

    func bottomBarSurface<S: InsettableShape>(in shape: S) -> some View {
        background { BottomBarFill(shape: shape).allowsHitTesting(false) }
    }

    func bottomBarPanel() -> some View {
        bottomBarSurface(in: RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous))
    }

    /// Flat tint for controls that already sit on glass.
    func insetSurface<S: InsettableShape>(in shape: S) -> some View { modifier(InsetSurface(shape: shape)) }
}
