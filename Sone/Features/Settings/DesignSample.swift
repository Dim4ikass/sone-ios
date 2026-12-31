import SwiftUI

enum GalleryBounds {
    static let choices: [AppDesignStyle?] = AppDesignStyle.allCases.map { Optional($0) } + [nil]

    static func destination(_ index: Int, step: Int) -> Int {
        min(choices.count - 1, max(0, index + step))
    }

    static func step(_ x: CGFloat, velocity: CGFloat, stride: CGFloat) -> Int {
        let projected = x + velocity * 0.12
        guard stride > 0, projected * x > 0, abs(projected) > stride * 0.25 else { return 0 }
        return projected < 0 ? 1 : -1
    }

    static func drag(_ translation: CGFloat, stride: CGFloat, index: Int, held: CGFloat = 0) -> CGFloat {
        let resistance: CGFloat = 0.1
        // A caught bounce has already been resisted once. Recover the pull before adding the new gesture.
        let atEdge = destination(index, step: held < 0 ? 1 : -1) == index
        let pull = (atEdge ? held / resistance : held) + translation
        let clamped = min(stride, max(-stride, pull))
        return destination(index, step: pull < 0 ? 1 : -1) == index ? clamped * resistance : clamped
    }
}

/// A fixed-scale, read-only scene. It shares the live palette and surface renderer without mounting screens
/// that would start playback observers, network requests or navigation while flipping between designs.
struct DesignSample: View {
    @EnvironmentObject private var appearance: AppearanceStore
    let design: AppDesignStyle
    let page: L10nKey
    let dark: Bool

    var body: some View {
        let wallpaper = appearance.preferences(for: design).wallpaper.resolvedBlock()
        let surface = design.tokens.palette(isDark: design == .blockworld || dark).surface
        SampleCard(design: design, page: page, dark: dark, wallpaper: wallpaper,
                   accent: wallpaper.accent.readable(on: surface).color)
    }
}

private struct SampleCard: View {
    @EnvironmentObject private var localization: LocalizationManager
    let design: AppDesignStyle
    let page: L10nKey
    let dark: Bool
    let wallpaper: Wallpaper
    let accent: Color

    private var isDark: Bool { design == .blockworld || dark }
    private var tokens: DesignTokens { design.tokens }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        VStack(spacing: 7) {
            HStack {
                heading(page, size: 18)
                Spacer()
                Image(systemName: page == .designPlayer ? "ellipsis" : "person.fill")
                    .font(.system(size: 12))
                    .frame(width: 28, height: 28)
                    .modifier(SamplePanel(radius: tokens.controlRadius ?? 14))
            }
            if page == .designPlayer {
                player
            } else {
                if page == .home { home } else { library }
                Spacer(minLength: 0)
                dock
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .font(.system(size: 11, weight: .semibold))
        .fontDesign(tokens.fontDesign ?? .default)
        .padding(14)
        .frame(width: 244, height: 374)
        .background {
            DesignBackdrop(style: design, dark: isDark, wallpaper: wallpaper)
                .overlay { (isDark ? Color.black : Color.white).opacity(0.3) }
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color.primary.opacity(0.22), lineWidth: 1) }
        .environment(\.appDesign, design)
        .environment(\.designGlow, accent)
        .environment(\.blockNightPalette, wallpaper == .blockCave || wallpaper == .blockSnow)
        .environment(\.colorScheme, isDark ? .dark : .light)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func heading(_ key: L10nKey, size: CGFloat) -> some View {
        if design == .blockworld {
            BlockTitle(text: localization[key], size: size * 0.72)
        } else {
            Text(localization[key])
                .font(.system(size: size, weight: tokens.titleWeight))
                .tracking(tokens.titleTracking)
        }
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                tile(.favorites, symbol: "heart.fill")
                tile(.mixChill, symbol: "moon.fill")
            }
            HStack(spacing: 6) {
                tile(.categoryAlbums, symbol: "clock.fill")
                tile(.mixEnergy, symbol: "bolt.fill")
            }
            heading(.mixes, size: 14)
            HStack(spacing: 8) {
                mix(index: 0)
                mix(index: 1)
            }
        }
    }

    private func tile(_ key: L10nKey, symbol: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).foregroundStyle(accent)
            Text(localization[key]).font(.system(size: 10, weight: .medium))
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
        .modifier(SamplePanel(radius: tokens.cardRadius / 2))
    }

    private func mix(index: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            MixPrint(kind: index == 0 ? nil : .daily, number: nil)
                .frame(width: 90, height: 90)
        }
        .frame(width: 90, alignment: .leading)
        .padding(6)
        .overlay(alignment: .top) {
            if design == .scrapbook {
                Rectangle().fill(accent.opacity(0.85)).frame(width: 42, height: 9).offset(y: -4)
            }
        }
        .rotationEffect(.degrees(design == .scrapbook ? (index == 0 ? -2 : 2) : 0))
    }

    private var library: some View {
        VStack(spacing: 6) {
            ForEach([L10nKey.favorites, .playlists, .recents, .categoryAlbums], id: \.self) { key in
                HStack(spacing: 10) {
                    art(key == .favorites || key == .recents ? 0 : 1, side: 36)
                    Text(localization[key])
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
                .padding(7)
                .modifier(SamplePanel(radius: tokens.cardRadius / 2))
            }
        }
    }

    private var dock: some View {
        VStack(spacing: 5) {
            HStack {
                art(0, side: 24)
                Text(localization[.mixDaily])
                Spacer(minLength: 0)
                Image(systemName: "play.fill")
                Image(systemName: "forward.end.fill")
            }
            .padding(6)
            .modifier(SamplePanel(radius: tokens.controlRadius ?? 18))
            HStack {
                ForEach(["house.fill", "magnifyingglass", "square.stack.fill", "plus"], id: \.self) { symbol in
                    let selected = symbol == (page == .home ? "house.fill" : "square.stack.fill")
                    Image(systemName: symbol)
                        .foregroundStyle(selected ? accent : Color.primary)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 32)
            .modifier(SamplePanel(radius: tokens.controlRadius ?? 16))
        }
    }

    private var player: some View {
        VStack(spacing: 10) {
            if design == .silk {
                ZStack {
                    Circle().fill(Color.black)
                    ForEach(0..<9, id: \.self) { ring in
                        Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                            .padding(CGFloat(ring * 5 + 2))
                    }
                    art(0, side: 74).clipShape(Circle())
                }
                .frame(width: 176, height: 176)
            } else if design == .neon {
                art(0, side: 244)
                    .frame(width: 216, height: 166)
                    .clipped()
                    .mask {
                        LinearGradient(colors: [.white, .white, .white, .clear],
                                       startPoint: .top, endPoint: .bottom)
                    }
            } else {
                art(0, side: 166)
                    .frame(height: 166)
                    .clipped()
                    .padding(5)
                    .modifier(SamplePanel(radius: tokens.panelRadius * 0.65))
            }
            HStack {
                heading(.mixDaily, size: 15)
                Spacer()
                Image(systemName: "heart.fill").foregroundStyle(accent)
            }
            meter
            HStack(spacing: 24) {
                Image(systemName: "backward.end.fill")
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(design == .milk ? Color.white : accent)
                Image(systemName: "forward.end.fill")
            }
            HStack(spacing: 21) {
                ForEach(["headphones", "speedometer", "slider.vertical.3", "square.and.arrow.up", "list.bullet"], id: \.self) {
                    Image(systemName: $0)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 25)
            .modifier(SamplePanel(radius: tokens.controlRadius ?? 13))
        }
    }

    @ViewBuilder
    private var meter: some View {
        if design == .neon || design == .blockworld {
            HStack(spacing: 2) {
                ForEach(0..<34, id: \.self) { i in
                    Rectangle()
                        .fill(i < 14 ? accent : Color.primary.opacity(0.32))
                        .frame(height: design == .neon ? CGFloat(3 + i * 7 % 13) : 6)
                }
            }
        } else {
            Capsule().fill(Color.primary.opacity(0.22)).frame(height: 4)
                .overlay(alignment: .leading) { Capsule().fill(accent).frame(width: 90) }
        }
    }

    private func art(_ index: Int, side: CGFloat) -> some View {
        let radius = design == .neon ? side * 0.09 : min(side * 0.15, tokens.coverRadius * 0.7)
        return Group {
            if design == .blockworld {
                Image(index == 0 ? "blockIsland" : "blockBlossom").resizable().scaledToFill()
            } else {
                WallpaperPreview(wallpaper: index == 0 ? .loopSilk : .standard, isDark: index == 0)
                    .overlay { Image(systemName: index == 0 ? "sun.max.fill" : "moon.fill")
                        .font(.system(size: side * 0.24)).foregroundStyle(.white) }
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

private struct SamplePanel: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background { SurfaceFill(shape: shape, isDense: true, isFrosted: false) }
            .overlay { SurfaceEdge(shape: shape, isDense: true) }
    }
}
