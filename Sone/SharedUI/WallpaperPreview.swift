import SwiftUI

/// A small copy of a built-in wallpaper in its own colors.
struct WallpaperPreview: View {
    let wallpaper: Wallpaper
    let isDark: Bool

    @State private var thumbnail: WallpaperThumbnails.Thumbnail?

    // Design previews already flatten the whole card, including its wallpaper.
    private let flattenScene: Bool

    init(wallpaper: Wallpaper, isDark: Bool, flattenScene: Bool = false) {
        self.flattenScene = flattenScene
        self.wallpaper = wallpaper
        self.isDark = isDark
    }

    var body: some View {
        if let scene = wallpaper.scene(isDark: isDark) {
            let drawing = WallpaperSceneView(scene: scene).clipped()
            if flattenScene {
                drawing.drawingGroup()
            } else {
                drawing
            }
        } else {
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
                .task(id: isDark) {
                    guard WallpaperThumbnails.cached(wallpaper, isDark: isDark) == nil else { return }
                    thumbnail = await WallpaperThumbnails.load(wallpaper, isDark: isDark)
                }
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
                thumbnail = await WallpaperThumbnails.load(photo)
            }
    }
}
