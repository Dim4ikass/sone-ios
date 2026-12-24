import SwiftUI

/// Soft light in the colors of the cover, behind the player and the lyrics. Tracks without a cover
/// show the wallpaper.
struct PlayerBackdrop: View {
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            if let palette = theme.coverPalette {
                let tones = palette.tones(for: colorScheme)
                // Without this layer the screen below would shine through while two covers change.
                tones.middle.color
                BackdropMesh(tones: tones, isMoving: !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled)
                    .id(tones)
                    .transition(.opacity)
            } else {
                WallpaperView()
                    .transition(.opacity)
            }
        }
        .animation(Motion.backdrop, value: theme.coverPalette)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// A mesh blends its colors by itself, so it needs no blur, which would cost far more.
private struct BackdropMesh: View {
    let tones: BackdropTones
    let isMoving: Bool

    var body: some View {
        // The light drifts a few points per second. More frames would not be visible.
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !isMoving)) { context in
            let time = isMoving ? context.date.timeIntervalSinceReferenceDate : 0
            MeshGradient(width: 3, height: 3, points: Self.points(at: time), colors: colors)
        }
    }

    private var colors: [Color] {
        let corner = tones.middle.mixed(with: tones.second, amount: 0.5)
        let rows: [RGB] = [
            tones.middle, tones.light, tones.second,
            tones.light, tones.middle, corner,
            tones.shadow, tones.middle.mixed(with: tones.shadow, amount: 0.6), tones.shadow
        ]
        return rows.map(\.color)
    }

    /// The corners stay in place, the points between them wander on slow, uneven waves.
    private static func points(at time: TimeInterval) -> [SIMD2<Float>] {
        func wave(_ middle: Double, _ size: Double, period: Double, phase: Double) -> Float {
            Float(middle + size * sin(time * 2 * .pi / period + phase))
        }
        let top = wave(0.5, 0.18, period: 31, phase: 0)
        let left = wave(0.45, 0.12, period: 27, phase: 1)
        let centerX = wave(0.5, 0.16, period: 23, phase: 2)
        let centerY = wave(0.48, 0.12, period: 29, phase: 4)
        let right = wave(0.42, 0.12, period: 37, phase: 3)
        let bottom = wave(0.5, 0.18, period: 33, phase: 5)
        return [
            SIMD2(0, 0), SIMD2(top, 0), SIMD2(1, 0),
            SIMD2(0, left), SIMD2(centerX, centerY), SIMD2(1, right),
            SIMD2(0, 1), SIMD2(bottom, 1), SIMD2(1, 1)
        ]
    }
}
