import SwiftUI

/// A small copy of a built-in wallpaper in its own colors.
struct WallpaperPreview: View {
    let wallpaper: Wallpaper
    let isDark: Bool

    @State private var thumbnail: WallpaperThumbnails.Thumbnail?

    init(wallpaper: Wallpaper, isDark: Bool) {
        self.wallpaper = wallpaper
        self.isDark = isDark
    }

    var body: some View {
        if let scene = wallpaper.scene(isDark: isDark) {
            WallpaperSceneView(scene: scene).clipped()
        } else {
            let shown = WallpaperThumbnails.cached(wallpaper, isDark: isDark) ?? thumbnail
            Wallpaper.plainColor(isDark: isDark).color
                .overlay {
                    if let shown {
                        Image(uiImage: shown.image)
                            .resizable()
                            .scaledToFill()
                            .contrast(shown.shift == nil ? 1 : WallpaperPhoto.Tone.contrast)
                            .brightness(shown.shift ?? 0)
                    }
                }
                .clipped()
                .task(id: isDark) { thumbnail = await WallpaperThumbnails.load(wallpaper, isDark: isDark) }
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
            .task(id: photo.id) { thumbnail = await WallpaperThumbnails.load(photo) }
    }
}
