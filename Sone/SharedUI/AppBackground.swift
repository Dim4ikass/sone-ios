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

/// Keep the selected wallpaper when adaptation is disabled.
struct PlayerBackdrop: View {
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var appearance: AppearanceStore
    @Environment(\.appDesign) private var design
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.visualsPaused) private var covered
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let isDark = colorScheme == .dark
        Group {
            if !appearance.isAdaptive {
                WallpaperView(allowsVideo: true)
            } else if design == .blockworld {
                WallpaperView()
                    .overlay {
                        LinearGradient(
                            colors: [.clear, .clear, Color.black.opacity(0.73), Color.black.opacity(0.55)],
                            startPoint: .top, endPoint: .bottom
                        )
                    }
            } else if design == .neon || design == .milk {
                MilkCoverGradient(isStrong: true)
            } else if design.isStudio && design != .silk {
                WallpaperView()
                    .overlay {
                        let shade = isDark ? Color.black : Color.white
                        LinearGradient(colors: [shade.opacity(0.08), shade.opacity(0.2), shade.opacity(0.55)],
                                       startPoint: .top, endPoint: .bottom)
                    }
            } else {
                Crossfade(theme.coverTones, animation: { _ in Motion.playerColor }) { tones in
                    if let tones {
                        BackdropMesh(
                            colors: BackdropMesh.colors(of: ToneCurve(tones, isDark: isDark), isDark: isDark),
                            isMoving: !covered && scenePhase == .active && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
                        )
                    } else {
                        WallpaperView()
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
    let isMoving: Bool

    var body: some View {
        // The light drifts slowly. More frames would cost power and not be visible.
        TimelineView(.animation(minimumInterval: 1.0 / 15, paused: !isMoving)) { context in
            MeshGradient(
                width: 3, height: 3,
                points: Self.points(at: context.date.timeIntervalSinceReferenceDate),
                colors: colors
            )
            // A picture of its own, so that the texts and the glass above it are not drawn again with every step of the
            // light. There is no material in it: a material would lose what it has to blur.
            .drawingGroup()
        }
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

    /// The corners stay in place, the points between them wander on slow, uneven waves.
    private static func points(at time: TimeInterval) -> [SIMD2<Float>] {
        func wave(_ middle: Double, _ size: Double, period: Double, phase: Double) -> Float {
            Float(middle + size * sin(time * 2 * .pi / period + phase))
        }
        let top = wave(0.5, 0.24, period: 17, phase: 0)
        let left = wave(0.45, 0.18, period: 15, phase: 1)
        let centerX = wave(0.5, 0.24, period: 13, phase: 2)
        let centerY = wave(0.48, 0.18, period: 16, phase: 4)
        let right = wave(0.42, 0.18, period: 21, phase: 3)
        let bottom = wave(0.5, 0.24, period: 19, phase: 5)
        return [
            SIMD2(0, 0), SIMD2(top, 0), SIMD2(1, 0),
            SIMD2(0, left), SIMD2(centerX, centerY), SIMD2(1, right),
            SIMD2(0, 1), SIMD2(bottom, 1), SIMD2(1, 1)
        ]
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
