import SwiftUI

/// Color of the surfaces that carry text. In the dark theme they stand out by being lighter, not by a shadow.
enum SurfaceTone {
    static func rgb(isDark: Bool) -> RGB { isDark ? RGB(0x23262C) : RGB(0xE6E9ED) }
}

/// Liquid Glass on iOS 26, frosted material on iOS 18, both with a hairline that catches the light.
/// Do not nest glass in glass: use `insetSurface` inside of panels.
private struct GlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    let isInteractive: Bool
    /// For bars above scrolling content: matt enough for small text on any picture.
    let isDense: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(Color(uiColor: .secondarySystemBackground), in: shape)
                .overlay { shape.strokeBorder(Color.primary.opacity(0.2), lineWidth: 1).allowsHitTesting(false) }
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26, *) {
                content
                    .background(tone, in: shape)
                    .overlay { hairline }
                    .glassEffect(.regular.interactive(isInteractive), in: shape)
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
            .background(tone, in: shape)
            .background(isDense ? Material.regular : Material.ultraThin, in: shape)
            .overlay { hairline }
    }

    private var tone: Color {
        let isDark = colorScheme == .dark
        guard isDense else { return isDark ? .white.opacity(0.04) : .white.opacity(0.12) }
        return SurfaceTone.rgb(isDark: isDark).color.opacity(isDark ? 0.58 : 0.62)
    }

    private var hairline: some View {
        shape
            .strokeBorder(edge, lineWidth: isDense ? 1 : 0.5)
            .allowsHitTesting(false)
    }

    /// Light catches the upper edge, fades out towards the middle and comes back a little at the lower one.
    private var edge: LinearGradient {
        let isDark = colorScheme == .dark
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

/// Flat tint with a hairline, for controls that already sit on glass.
private struct InsetSurface<S: InsettableShape>: ViewModifier {
    let shape: S

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark
        content
            .background(isDark ? Color.white.opacity(0.1) : Color.black.opacity(0.06), in: shape)
            .overlay {
                shape
                    .strokeBorder(isDark ? Color.white.opacity(0.1) : Color.black.opacity(0.07), lineWidth: 0.5)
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

private struct SheetBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        Rectangle()
            .fill(.ultraThinMaterial)
            .overlay { SurfaceTone.rgb(isDark: isDark).color.opacity(isDark ? 0.4 : 0.35) }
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
    }

    /// Flat tint for controls that already sit on glass.
    func insetSurface<S: InsettableShape>(in shape: S) -> some View { modifier(InsetSurface(shape: shape)) }
}
