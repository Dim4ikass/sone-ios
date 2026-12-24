import SwiftUI

/// A tiny screen in one of the designs: its wallpaper with a card, a cover and a progress bar.
struct DesignPreview: View {
    @Environment(\.colorScheme) private var colorScheme

    let design: AppDesignStyle
    /// Less detail for very small sizes.
    var isMini = false

    var body: some View {
        let tokens = design.tokens
        VStack(alignment: .leading, spacing: 0) {
            if !isMini {
                Text(verbatim: "Aa")
                    .font(.title2.weight(tokens.titleWeight))
                    .fontDesign(tokens.fontDesign ?? .default)
                    .tracking(tokens.titleTracking)
            }
            Spacer(minLength: 0)
            card(tokens)
        }
        .padding(isMini ? 6 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background { WallpaperPreview(wallpaper: design.defaultWallpaper, isDark: colorScheme == .dark) }
        .clipped()
        .environment(\.appDesign, design)
        .environment(\.designGlow, accent)
        .accessibilityHidden(true)
    }

    private var accent: Color {
        design.defaultWallpaper.accent.readable(on: design.tokens.palette(isDark: colorScheme == .dark).surface).color
    }

    private func card(_ tokens: DesignTokens) -> some View {
        let shape = RoundedRectangle(cornerRadius: tokens.panelRadius * (isMini ? 0.34 : 0.5), style: .continuous)
        let side: CGFloat = isMini ? 16 : 28
        return VStack(spacing: isMini ? 5 : 8) {
            HStack(spacing: isMini ? 5 : 8) {
                RoundedRectangle(cornerRadius: tokens.coverRadius * 0.45, style: .continuous)
                    .fill(accent)
                    .frame(width: side, height: side)
                VStack(alignment: .leading, spacing: isMini ? 3 : 5) {
                    line(opacity: 0.85)
                    line(opacity: 0.4).padding(.trailing, isMini ? 6 : 18)
                }
            }
            bar(tokens)
        }
        .padding(isMini ? 6 : 10)
        .background { SurfaceFill(shape: shape) }
        .overlay { SurfaceEdge(shape: shape) }
    }

    private func line(opacity: Double) -> some View {
        Capsule().fill(Color.primary.opacity(opacity)).frame(height: isMini ? 3 : 4)
    }

    @ViewBuilder
    private func bar(_ tokens: DesignTokens) -> some View {
        if tokens.hasScales {
            ScaleTicks(steps: isMini ? 12 : 24, longEvery: 6)
                .fill(accent)
                .frame(height: isMini ? 5 : 8)
        } else {
            RoundedRectangle(cornerRadius: tokens.hasSquareBars ? 0 : 2, style: .continuous)
                .fill(Color.primary.opacity(0.2))
                .overlay(alignment: .leading) {
                    GeometryReader { geometry in
                        RoundedRectangle(cornerRadius: tokens.hasSquareBars ? 0 : 2, style: .continuous)
                            .fill(accent)
                            .frame(width: geometry.size.width * 0.45)
                    }
                }
                .frame(height: tokens.hasSquareBars ? 2 : 4)
        }
    }
}
