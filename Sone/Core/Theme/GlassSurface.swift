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

    @Environment(\.appDesign) private var design
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(solid, in: shape)
                .overlay { shape.strokeBorder(Color.primary.opacity(0.2), lineWidth: 1).allowsHitTesting(false) }
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26, *) {
                content
                    .background { SurfaceFill(shape: shape, isDense: isDense, isFrosted: false) }
                    .overlay { SurfaceEdge(shape: shape, isDense: isDense) }
                    // Switched off instead of left out: the content keeps its state when the design changes.
                    .glassEffect(design == .liquidGlass ? .regular.interactive(isInteractive) : .identity, in: shape)
            } else {
                frosted(content)
            }
            #else
            frosted(content)
            #endif
        }
    }

    private func frosted(_ content: Content) -> some View {
        content
            .background { SurfaceFill(shape: shape, isDense: isDense) }
            .overlay { SurfaceEdge(shape: shape, isDense: isDense) }
    }

    private var solid: Color {
        guard design != .liquidGlass else { return Color(uiColor: .secondarySystemBackground) }
        return design.tokens.palette(isDark: colorScheme == .dark).surface.color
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
struct GlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: spacing, content: content)
        } else {
            content()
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
        if reduceTransparency {
            content
        } else {
            content.presentationBackground { SheetBackdrop() }
        }
    }
}

/// iOS 26 blurs the content below the status bar, but not the glass in it. `fadesAtTop` hides both.
private struct NoTopEdgeEffect: ViewModifier {
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            content.scrollEdgeEffectHidden(true, for: .top)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

extension View {
    func withoutTopEdgeEffect() -> some View { modifier(NoTopEdgeEffect()) }

    func glassSheet() -> some View { modifier(GlassSheet()) }

    /// - Parameter isDense: For bars that float above scrolling content.
    func glassSurface<S: InsettableShape>(in shape: S, interactive: Bool = false, isDense: Bool = false) -> some View {
        modifier(GlassSurface(shape: shape, isInteractive: interactive, isDense: isDense))
    }

    /// Glass panel with the standard corner radius.
    func glassPanel(isDense: Bool = false) -> some View {
        glassSurface(in: RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous), isDense: isDense)
            .overlay { if !isDense { PrintFrame() } }
    }

    /// Flat tint for controls that already sit on glass.
    func insetSurface<S: InsettableShape>(in shape: S) -> some View { modifier(InsetSurface(shape: shape)) }
}
