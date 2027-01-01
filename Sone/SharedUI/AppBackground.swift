import SwiftUI

/// The one background behind every screen: the wallpaper, on request in the colors of the current cover. All screens
/// show the same picture, so a change of the tab leaves it untouched.
struct AppBackground: View {
    var allowsVideo = false

    var body: some View {
        WallpaperView(allowsVideo: allowsVideo)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Neon uses a solid player surface. Other designs keep their own background treatment.
struct PlayerBackdrop: View {
    let studio: Bool
    let live: Bool

    init(studio: Bool = false, live: Bool = false) {
        self.studio = studio
        self.live = live
    }

    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var appearance: AppearanceStore
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        Group {
            if studio {
                Crossfade(theme.coverTones, animation: { _ in Motion.playerColor }) { tones in
                    LinearGradient(colors: [StudioPalette.color(tones, at: 0.40), StudioPalette.color(tones, at: 0.34),
                                            StudioPalette.color(tones, at: 0.27)], startPoint: .top, endPoint: .bottom)
                }
            } else if design == .scrapbook && !live {
                WallpaperView(showsMotion: false)
            } else if design == .neon {
                Crossfade(appearance.isAdaptive ? theme.coverTones : nil, animation: { _ in Motion.playerColor }) { tones in
                    if let tones {
                        ToneCurve(tones, isDark: isDark).color(at: isDark ? 0.29 : 0.63).rgb.color
                    } else {
                        (isDark ? RGB(0x101116) : RGB(0xF5F5FA)).color
                    }
                }
            } else if design == .milk {
                MilkCoverGradient(isStrong: true)
            } else if !appearance.isAdaptive || design == .blockworld || design == .aero {
                WallpaperView(showsMotion: false)
            } else {
                Crossfade(theme.coverTones, animation: { _ in Motion.playerColor }) { tones in
                    if let tones {
                        BackdropMesh(colors: BackdropMesh.colors(of: ToneCurve(tones, isDark: isDark), isDark: isDark))
                    } else {
                        WallpaperView(showsMotion: false)
                    }
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
/// A mesh blends its colors by itself, so it needs no blur, which would cost far more.
private struct BackdropMesh: View {
    let colors: [Color]
    var body: some View {
        MeshGradient(width: 3, height: 3, points: [
            SIMD2<Float>(0, 0), SIMD2(0.52, 0), SIMD2(1, 0),
            SIMD2(0, 0.39), SIMD2(0.42, 0.57), SIMD2(1, 0.46),
            SIMD2(0, 1), SIMD2(0.55, 1), SIMD2(1, 1)
        ], colors: colors)
    }

    /// Never brighter than the middle of the curve in the dark theme and never darker than its first third in
    /// the light one, so that text stays readable on any cover.
    static func colors(of curve: ToneCurve, isDark: Bool) -> [Color] {
        let places = [
            0.34, 0.48, 0.3,
            0.24, 0.36, 0.44,
            0.06, 0.2, 0.1
        ]
        return places.map { curve.color(at: isDark ? $0 : $0 + 0.4).rgb.color }
    }

}

/// Both player sizes use the same contrast-limited palette, even with adaptive wallpapers off.
struct MilkCoverGradient: View {
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var scheme
    /// The full player shows more of the color of the song than the small one.
    var isStrong = false

    var body: some View {
        let dark = scheme == .dark
        // Places on the tone curve, from top to bottom. The color is richest around the middle of the dark curve
        // and towards the start of the light one.
        let places: [Double] = isStrong
            ? (dark ? [0.54, 0.43, 0.22] : [0.6, 0.44, 0.7])
            : (dark ? [0.45, 0.32, 0.11] : [0.87, 0.72, 0.92])
        Crossfade(theme.coverTones, animation: { _ in Motion.playerColor }) { tones in
            if let tones {
                let curve = ToneCurve(tones, isDark: dark)
                LinearGradient(colors: places.map { curve.color(at: $0).rgb.color },
                               startPoint: UnitPoint(x: 0.2, y: 0), endPoint: UnitPoint(x: 0.8, y: 1))
            } else {
                (dark ? RGB(0x242631) : RGB(0xECECF2)).color
            }
        }
        .allowsHitTesting(false)
    }
}
