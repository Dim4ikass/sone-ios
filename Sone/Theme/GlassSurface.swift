import SwiftUI

/// Liquid Glass on iOS 26, frosted material with a hairline edge on iOS 18.
/// Do not nest glass in glass: use `insetSurface` inside of panels.
private struct GlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    let isInteractive: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(Color(uiColor: .secondarySystemBackground), in: shape)
                .overlay { shape.strokeBorder(Color.primary.opacity(0.2), lineWidth: 1) }
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26, *) {
                content.glassEffect(.regular.interactive(isInteractive), in: shape)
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
            .background(.ultraThinMaterial, in: shape)
            .overlay { shape.strokeBorder(edge, lineWidth: 0.5) }
    }

    /// Light catches the upper edge and fades out towards the bottom.
    private var edge: LinearGradient {
        let isDark = colorScheme == .dark
        return LinearGradient(
            colors: [
                Color.white.opacity(isDark ? 0.32 : 0.9),
                Color.white.opacity(isDark ? 0.06 : 0.25)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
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

/// A sheet that lets the screen below shine through. iOS 26 does that by itself.
private struct GlassSheet: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26, *) {
                content
            } else {
                content.presentationBackground(.ultraThinMaterial)
            }
            #else
            content.presentationBackground(.ultraThinMaterial)
            #endif
        }
    }
}

/// iOS 26 blurs the content below the status bar. The tabs show their wallpaper there instead.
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

    func glassSurface<S: InsettableShape>(in shape: S, interactive: Bool = false) -> some View {
        modifier(GlassSurface(shape: shape, isInteractive: interactive))
    }

    /// Glass panel with the standard corner radius.
    func glassPanel() -> some View {
        glassSurface(in: RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous))
    }

    /// Flat tint for controls that already sit on glass.
    func insetSurface<S: Shape>(in shape: S) -> some View {
        background(Color.primary.opacity(0.08), in: shape)
    }
}
