import SwiftUI

/// The current wallpaper, edge to edge behind a screen.
struct WallpaperView: View {
    @EnvironmentObject private var appearance: AppearanceStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            WallpaperContentView(content: appearance.look.content, colorScheme: colorScheme)
                .id(appearance.look.id)
                .transition(.opacity)
        }
        .animation(Motion.backdrop, value: appearance.look)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct WallpaperContentView: View {
    let content: WallpaperLook.Content
    let colorScheme: ColorScheme

    var body: some View {
        switch content {
        case .picture(let image):
            Color.clear
                .overlay {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
        case .photo(let photo):
            WallpaperPhotoView(photo: photo, colorScheme: colorScheme)
        case .drawing(let palette):
            WallpaperPresetView(palette: palette)
        case .color(let color):
            color.color
        }
    }
}

/// Keeps text readable by toning the photo itself. A gray veil on top would look dirty.
struct WallpaperPhotoView: View {
    let photo: WallpaperPhoto
    let colorScheme: ColorScheme

    var body: some View {
        Color.clear
            .overlay {
                Image(uiImage: photo.image)
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
            .contrast(0.9)
            .brightness(brightnessShift)
    }

    private var brightnessShift: Double {
        if colorScheme == .dark {
            return -min(0.45, max(0, photo.brightness - 0.18))
        }
        return min(0.45, max(0, 0.78 - photo.brightness))
    }
}

/// Procedural wallpaper: a soft color mesh, optionally with layered ridges.
struct WallpaperPresetView: View {
    let palette: WallpaperPalette

    var body: some View {
        ZStack {
            MeshGradient(width: 3, height: 3, points: Self.points, colors: meshColors)
            if palette.hasRidges {
                ForEach(Ridge.all) { ridge in
                    RidgeShape(ridge: ridge).fill(fill(for: ridge))
                }
            }
        }
    }

    private static let points: [SIMD2<Float>] = [
        SIMD2(0, 0), SIMD2(0.55, 0), SIMD2(1, 0),
        SIMD2(0, 0.42), SIMD2(0.38, 0.5), SIMD2(1, 0.36),
        SIMD2(0, 1), SIMD2(0.6, 1), SIMD2(1, 1)
    ]

    private var meshColors: [Color] {
        let base = palette.base
        let middle = palette.middle
        let light = palette.light
        let tones: [RGB] = [
            middle, base, base,
            light.mixed(with: middle, amount: 0.25), middle, base.mixed(with: middle, amount: 0.4),
            base, base.mixed(with: middle, amount: 0.6), light.mixed(with: middle, amount: 0.55)
        ]
        return tones.map { $0.color }
    }

    /// Each ridge is lit along its crest and sinks into the base tone.
    private func fill(for ridge: Ridge) -> LinearGradient {
        let crest = palette.middle.mixed(with: palette.light, amount: ridge.light)
        return LinearGradient(
            colors: [crest.color, palette.base.mixed(with: palette.middle, amount: 0.35).color],
            startPoint: UnitPoint(x: 0.35, y: ridge.baseline - ridge.height),
            endPoint: UnitPoint(x: 0.6, y: min(1, ridge.baseline + 0.4))
        )
    }
}

private struct Ridge: Identifiable {
    let id: Int
    /// Vertical position and wave height as a share of the screen height.
    let baseline: CGFloat
    let height: CGFloat
    let frequency: CGFloat
    let phase: CGFloat
    /// How bright the crest is, from 0 to 1.
    let light: Double

    static let all: [Ridge] = [
        Ridge(id: 0, baseline: 0.34, height: 0.07, frequency: 3.4, phase: 0.6, light: 0.45),
        Ridge(id: 1, baseline: 0.55, height: 0.08, frequency: 2.7, phase: 2.9, light: 0.7),
        Ridge(id: 2, baseline: 0.78, height: 0.07, frequency: 3.1, phase: 5.1, light: 1)
    ]
}

private struct RidgeShape: Shape {
    let ridge: Ridge

    func path(in rect: CGRect) -> Path {
        let steps = 60
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for step in 0...steps {
            let x = CGFloat(step) / CGFloat(steps)
            let swell: CGFloat = sin(x * ridge.frequency + ridge.phase)
            let ripple: CGFloat = sin(x * ridge.frequency * 2.2 + ridge.phase * 1.7)
            let y: CGFloat = ridge.baseline + ridge.height * (swell + ripple * 0.3)
            path.addLine(to: CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
