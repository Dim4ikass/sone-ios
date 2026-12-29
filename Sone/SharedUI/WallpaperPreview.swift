import SwiftUI

/// A small copy of a built-in wallpaper in its own colors.
struct WallpaperPreview: View {
    let wallpaper: Wallpaper
    let isDark: Bool

    // Design previews already flatten the whole card, including its wallpaper.
    private let flattenScene: Bool

    init(wallpaper: Wallpaper, isDark: Bool, flattenScene: Bool = false) {
        self.flattenScene = flattenScene
        self.wallpaper = wallpaper
        self.isDark = isDark
    }

    var body: some View {
        if wallpaper == .blockAuto {
            HStack(spacing: 0) {
                WallpaperTile(wallpaper: .blockValley, isDark: true)
                WallpaperTile(wallpaper: .blockCave, isDark: true)
            }
        } else if let scene = wallpaper.scene(isDark: isDark) {
            let drawing = WallpaperSceneView(scene: scene).clipped()
            if flattenScene {
                drawing.drawingGroup()
            } else {
                drawing
            }
        } else {
            WallpaperTile(wallpaper: wallpaper, isDark: isDark)
                .id(wallpaper.id + (isDark ? ".dark" : ".light"))
                .overlay {
                    if wallpaper.loopAsset != nil { wallpaper.loopVeil(dark: isDark) }
                }
        }
    }
}

private struct WallpaperTile: View {
    let wallpaper: Wallpaper
    let isDark: Bool
    @State private var thumbnail: WallpaperThumbnails.Thumbnail?

    init(wallpaper: Wallpaper, isDark: Bool) {
        self.wallpaper = wallpaper
        self.isDark = isDark
    }

    var body: some View {
        let shown = WallpaperThumbnails.cached(wallpaper, isDark: isDark) ?? thumbnail
        Wallpaper.plainColor(isDark: isDark).color
            .overlay {
                if let shown {
                    let image = Image(uiImage: shown.image).resizable().scaledToFill()
                    if let shift = shown.shift {
                        image.contrast(WallpaperPhoto.Tone.contrast).brightness(shift)
                    } else {
                        image
                    }
                }
            }
            .clipped()
            .task(id: wallpaper.id + (isDark ? ".dark" : ".light")) {
                guard WallpaperThumbnails.cached(wallpaper, isDark: isDark) == nil else { return }
                let loaded = await WallpaperThumbnails.load(wallpaper, isDark: isDark)
                if !Task.isCancelled { thumbnail = loaded }
            }
    }
}

/// The user's photo with its crop, drawn from a small copy.
struct WallpaperPhotoPreview: View {
    let photo: WallpaperPhoto
    let crop: WallpaperCrop
    let isDark: Bool

    @State private var thumbnail: WallpaperThumbnails.Thumbnail?

    init(photo: WallpaperPhoto, crop: WallpaperCrop, isDark: Bool) {
        self.photo = photo
        self.crop = crop
        self.isDark = isDark
    }

    var body: some View {
        Wallpaper.plainColor(isDark: isDark).color
            .overlay {
                if let shown = WallpaperThumbnails.cached(photo) ?? thumbnail {
                    CroppedPhoto(image: shown.image, crop: crop)
                        .contrast(WallpaperPhoto.Tone.contrast)
                        .brightness(photo.tone(isDark: isDark).shift)
                }
            }
            .task(id: photo.id) {
                guard WallpaperThumbnails.cached(photo) == nil else { return }
                let loaded = await WallpaperThumbnails.load(photo)
                if !Task.isCancelled { thumbnail = loaded }
            }
    }
}
