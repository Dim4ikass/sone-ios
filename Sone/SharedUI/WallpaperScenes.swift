import SwiftUI

/// Draws the wallpapers that need no picture. All of them stand still, so they cost nothing after the first frame.
struct WallpaperSceneView: View {
    let scene: WallpaperScene

    var body: some View {
        switch scene.kind {
        case .aura: AuraScene(scene: scene)
        case .grid: GridScene(scene: scene)
        case .gradient:
            LinearGradient(
                colors: [scene.tones[0].color, scene.tones[0].mixed(with: scene.base, amount: 0.62).color, scene.base.color],
                startPoint: .top, endPoint: .bottom
            )
        case .paper: PaperScene(scene: scene)
        }
    }
}

// MARK: - Aura

/// Spheres of light over a dim mesh. Gradients are soft by themselves, a blur would cost far more.
private struct AuraScene: View {
    let scene: WallpaperScene

    /// Dim enough for white text above the brightest place.
    private struct Sphere: Identifiable {
        let id: Int
        let tone: Int
        let center: UnitPoint
        /// Share of the width.
        let radius: CGFloat
        let strength: Double
    }

    private static let spheres = [
        Sphere(id: 0, tone: 0, center: UnitPoint(x: 0.86, y: 0.1), radius: 0.95, strength: 0.6),
        Sphere(id: 1, tone: 1, center: UnitPoint(x: 0.04, y: 0.42), radius: 0.9, strength: 0.6),
        Sphere(id: 2, tone: 0, center: UnitPoint(x: 0.9, y: 0.86), radius: 0.85, strength: 0.42),
        // The bright core of the first sphere, and a small one that answers it.
        Sphere(id: 3, tone: 2, center: UnitPoint(x: 0.8, y: 0.07), radius: 0.42, strength: 0.34),
        Sphere(id: 4, tone: 2, center: UnitPoint(x: 0.16, y: 0.92), radius: 0.5, strength: 0.24)
    ]

    private static let points: [SIMD2<Float>] = [
        SIMD2(0, 0), SIMD2(0.55, 0), SIMD2(1, 0),
        SIMD2(0, 0.42), SIMD2(0.38, 0.5), SIMD2(1, 0.36),
        SIMD2(0, 1), SIMD2(0.6, 1), SIMD2(1, 1)
    ]

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                MeshGradient(width: 3, height: 3, points: Self.points, colors: mesh)
                ForEach(Self.spheres) { sphere in
                    let color = scene.tones[sphere.tone].color
                    RadialGradient(
                        colors: [
                            color.opacity(sphere.strength), color.opacity(sphere.strength * 0.62),
                            color.opacity(sphere.strength * 0.2), color.opacity(0)
                        ],
                        center: sphere.center, startRadius: 0, endRadius: geometry.size.width * sphere.radius
                    )
                }
            }
        }
    }

    private var mesh: [Color] {
        let shares: [(tone: Int, amount: Double)] = [
            (1, 0.16), (0, 0.12), (0, 0.3),
            (1, 0.3), (1, 0.1), (0, 0.08),
            (2, 0.12), (1, 0.08), (0, 0.18)
        ]
        return shares.map { scene.base.mixed(with: scene.tones[$0.tone], amount: $0.amount).color }
    }
}

// MARK: - Swiss

private struct GridScene: View {
    let scene: WallpaperScene

    private static let step: CGFloat = 12

    var body: some View {
        let ink = scene.tones[0].color
        ZStack {
            scene.base.color
            GridLines(step: Self.step).fill(ink.opacity(scene.isDark ? 0.035 : 0.04))
            GridLines(step: Self.step * 6).fill(ink.opacity(scene.isDark ? 0.09 : 0.1))
        }
    }
}

private struct GridLines: Shape {
    let step: CGFloat

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        for x in stride(from: rect.minX + step, to: rect.maxX, by: step) {
            path.addRect(CGRect(x: x, y: rect.minY, width: 0.5, height: rect.height))
        }
        for y in stride(from: rect.minY + step, to: rect.maxY, by: step) {
            path.addRect(CGRect(x: rect.minX, y: y, width: rect.width, height: 0.5))
        }
        return path
    }
}

// MARK: - Scrapbook

private struct PaperScene: View {
    let scene: WallpaperScene

    var body: some View {
        let ink = scene.tones[1].color
        ZStack {
            LinearGradient(
                colors: [scene.tones[0].color, scene.base.color],
                startPoint: UnitPoint(x: 0.2, y: 0), endPoint: UnitPoint(x: 0.7, y: 1)
            )
            PaperGrain(grains: PaperGrain.specks).fill(ink.opacity(scene.isDark ? 0.07 : 0.1))
            PaperGrain(grains: PaperGrain.fibers).fill(ink.opacity(scene.isDark ? 0.06 : 0.08))
        }
    }
}

/// Fine irregularities of paper. The same ones at every start, because the wallpaper is drawn in several layers.
private struct PaperGrain: Shape {
    struct Grain {
        let x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat
    }

    let grains: [Grain]

    nonisolated static let specks = make(count: 900, seed: 7) { random in
        let side = 0.5 + 0.9 * random()
        return (side, side)
    }
    /// Lying and standing ones by turns.
    nonisolated static let fibers = make(count: 260, seed: 41) { random in
        let length = 4 + 12 * random()
        return random() < 0.6 ? (length, 0.5) : (0.5, length)
    }

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        for grain in grains {
            path.addRect(CGRect(
                x: rect.minX + grain.x * rect.width, y: rect.minY + grain.y * rect.height,
                width: grain.width, height: grain.height
            ))
        }
        return path
    }

    nonisolated private static func make(
        count: Int, seed: UInt64, size: (_ random: () -> CGFloat) -> (CGFloat, CGFloat)
    ) -> [Grain] {
        var state = seed
        func random() -> CGFloat {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat(state >> 40) / CGFloat(1 << 24)
        }
        return (0..<count).map { _ in
            let (x, y) = (random(), random())
            let (width, height) = size(random)
            return Grain(x: x, y: y, width: width, height: height)
        }
    }
}
