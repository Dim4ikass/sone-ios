import SwiftUI

/// The one background behind every screen: the chosen wallpaper, or a slowly moving gradient in the colors
/// of the current cover. It follows the clock, so all screens show the same picture at the same moment and
/// a change of the tab leaves it untouched.
struct AppBackground: View {
    @EnvironmentObject private var appearance: AppearanceStore
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.isActiveTab) private var isActiveTab

    var body: some View {
        CoverBackdrop(tones: appearance.isAdaptive ? theme.coverTones : nil, isMoving: isActiveTab)
    }
}

/// Behind the player and the lyrics. Follows the cover, whatever the settings say.
struct PlayerBackdrop: View {
    @EnvironmentObject private var theme: ThemeManager

    var body: some View {
        CoverBackdrop(tones: theme.coverTones, isMoving: true)
    }
}

/// Without a cover the wallpaper is shown.
private struct CoverBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    let tones: CoverTones?
    let isMoving: Bool

    var body: some View {
        ZStack {
            // Always there, otherwise two covers would shine through each other while they change.
            WallpaperView()
            if let tones {
                BackdropMesh(
                    colors: BackdropMesh.colors(of: ToneCurve(tones, isDark: colorScheme == .dark), isDark: colorScheme == .dark),
                    isMoving: isMoving && scenePhase == .active && !reduceMotion
                        && !ProcessInfo.processInfo.isLowPowerModeEnabled
                )
                .id(tones)
                .transition(.opacity)
            }
        }
        .animation(Motion.backdrop, value: tones)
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
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isMoving)) { context in
            MeshGradient(
                width: 3, height: 3,
                points: Self.points(at: context.date.timeIntervalSinceReferenceDate),
                colors: colors
            )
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
