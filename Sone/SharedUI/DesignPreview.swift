import SwiftUI

/// A tiny screen in one of the designs: its wallpaper with a card, a cover and a progress bar. A design that orders its
/// screens by cards shows two of them, a section with tiles and a list.
struct DesignPreview: View {
    @Environment(\.colorScheme) private var colorScheme

    let design: AppDesignStyle
    /// Less detail for very small sizes.
    var isMini = false

    var body: some View {
        let tokens = design.tokens
        VStack(alignment: .leading, spacing: 0) {
            if design == .blockworld && !isMini {
                BlockTitle(text: "Aa", size: 19)
            } else if !isMini {
                Text(verbatim: "Aa")
                    // A fixed size: a preview does not grow with the text of the system.
                    .font(.system(size: tokens.hasSectionCards ? 17 : 22, weight: tokens.titleWeight))
                    .fontDesign(tokens.fontDesign ?? .default)
                    .tracking(tokens.titleTracking)
            }
            Spacer(minLength: 0)
            if tokens.hasSectionCards {
                VStack(spacing: isMini ? 4 : 6) {
                    if !isMini { tiles(tokens) }
                    rows(tokens)
                }
            } else {
                card(tokens)
            }
        }
        .padding(isMini ? 6 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background { WallpaperPreview(wallpaper: design.defaultWallpaper, isDark: colorScheme == .dark) }
        .clipped()
        .environment(\.appDesign, design)
        .environment(\.colorScheme, design == .blockworld ? .dark : colorScheme)
        .environment(\.designGlow, accent)
        .accessibilityHidden(true)
    }

    private var accent: Color {
        let isDark = design == .blockworld || colorScheme == .dark
        return design.defaultWallpaper.accent.readable(on: design.tokens.palette(isDark: isDark).surface).color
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
        .modifier(PreviewSurface(shape: shape))
    }

    // MARK: - Cards of a section

    /// Headline and two tiles in one card.
    private func tiles(_ tokens: DesignTokens) -> some View {
        let tile = RoundedRectangle(cornerRadius: tokens.cardRadius * 0.4, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            line(opacity: 0.85).frame(width: 42)
            HStack(spacing: 5) {
                ForEach([0.9, 0.55], id: \.self) { strength in
                    HStack(spacing: 5) {
                        Rectangle().fill(accent.opacity(strength)).frame(width: 20, height: 20)
                        line(opacity: 0.5)
                    }
                    .padding(.trailing, 5)
                    .clipShape(tile)
                    .insetSurface(in: tile)
                }
            }
        }
        .padding(8)
        .modifier(PreviewSurface(shape: cardShape(tokens)))
    }

    /// Songs with a line between them, the first one plays.
    private func rows(_ tokens: DesignTokens) -> some View {
        let side: CGFloat = isMini ? 9 : 12
        return VStack(spacing: isMini ? 4 : 5) {
            ForEach([true, false], id: \.self) { isCurrent in
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(accent.opacity(isCurrent ? 1 : 0.5))
                        .frame(width: side, height: side)
                    Capsule()
                        .fill(isCurrent ? accent : Color.primary.opacity(0.45))
                        .frame(height: 3)
                        .padding(.trailing, isCurrent ? 14 : 26)
                }
                if isCurrent { Rectangle().fill(Color.primary.opacity(0.14)).frame(height: 0.5) }
            }
        }
        .padding(isMini ? 6 : 8)
        .modifier(PreviewSurface(shape: cardShape(tokens)))
    }

    private func cardShape(_ tokens: DesignTokens) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: tokens.panelRadius * (isMini ? 0.34 : 0.45), style: .continuous)
    }

    // MARK: - Parts

    private func line(opacity: Double) -> some View {
        Capsule().fill(Color.primary.opacity(opacity)).frame(height: isMini ? 3 : 4)
    }

    @ViewBuilder
    private func bar(_ tokens: DesignTokens) -> some View {
        if design == .blockworld {
            HStack(spacing: 1) {
                ForEach(0..<12, id: \.self) { index in
                    Rectangle().fill(index < 5 ? accent : Color.primary.opacity(0.25))
                }
            }
            .frame(height: isMini ? 4 : 6)
            .background { Color.black }
        } else if tokens.hasScales {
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

/// The surface of a design without a material, which could not blur anything in a preview that is drawn as one picture.
private struct PreviewSurface: ViewModifier {
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var colorScheme

    let shape: RoundedRectangle

    init(shape: RoundedRectangle) { self.shape = shape }

    func body(content: Content) -> some View {
        content
            .background {
                if design == .liquidGlass { shape.fill(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.42)) }
                SurfaceFill(shape: shape, isFrosted: false)
            }
            .overlay { SurfaceEdge(shape: shape) }
    }
}
