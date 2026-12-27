import SwiftUI

/// The same contrast treatment also applies to the wallpaper copies behind the floating bars.
struct WallpaperView: View {
    @EnvironmentObject private var appearance: AppearanceStore

    var body: some View {
        Crossfade(appearance.look, animation: { $0.isOfDesign ? Motion.design : Motion.backdrop }) { look in
            WallpaperContentView(content: look.content, crop: appearance.crop)
        }
        .overlay {
            if appearance.resolvedWallpaper.design == .blockworld {
                let dark = appearance.resolvedWallpaper == .blockCave || appearance.resolvedWallpaper == .blockLava
                LinearGradient(
                    colors: [
                        Color.black.opacity(dark ? 0.30 : 0.46),
                        Color.black.opacity(dark ? 0.18 : 0.28),
                        Color.black.opacity(dark ? 0.40 : 0.54)
                    ],
                    startPoint: .top, endPoint: .bottom
                )
            }
        }
    }
}

private struct WallpaperContentView: View {
    let content: WallpaperLook.Content
    let crop: WallpaperCrop

    var body: some View {
        switch content {
        case .picture(let image): CroppedPhoto(image: image, crop: WallpaperCrop())
        case .photo(let image): CroppedPhoto(image: image, crop: crop)
        case .scene(let scene): WallpaperSceneView(scene: scene)
        case .color(let color): color.color
        }
    }
}

/// Fills its frame with the chosen part of a picture.
struct CroppedPhoto: View {
    let image: UIImage
    let crop: WallpaperCrop

    var body: some View {
        GeometryReader { geometry in
            let frame = crop.frame(of: image.size, in: geometry.size)
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
        }
        .clipped()
    }
}
