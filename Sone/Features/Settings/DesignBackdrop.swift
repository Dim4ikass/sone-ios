import SwiftUI

/// A still preview of the same source and photo crop as the selected design.
struct DesignBackdrop: View {
    @EnvironmentObject private var appearance: AppearanceStore
    let style: AppDesignStyle
    let dark: Bool
    var wallpaper: Wallpaper? = nil

    var body: some View {
        let chosen = wallpaper ?? appearance.preferences(for: style).wallpaper
        if chosen == .photo, let photo = appearance.photo {
            WallpaperPhotoPreview(photo: photo, crop: appearance.crop, isDark: dark)
        } else {
            WallpaperPreview(wallpaper: chosen.resolvedBlock(), isDark: dark, flattenScene: true)
        }
    }
}
