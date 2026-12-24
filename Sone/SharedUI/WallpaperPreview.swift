import ImageIO
import SwiftUI

/// A small copy of a built-in wallpaper in its own colors.
struct WallpaperPreview: View {
    let wallpaper: Wallpaper
    let isDark: Bool

    /// The picture and how much brighter it has to be, see `Wallpaper.needsTone`.
    private struct Thumbnail: @unchecked Sendable {
        let image: UIImage
        let shift: Double?
    }

    @State private var thumbnail: Thumbnail?

    init(wallpaper: Wallpaper, isDark: Bool) {
        self.wallpaper = wallpaper
        self.isDark = isDark
    }

    var body: some View {
        if let scene = wallpaper.scene(isDark: isDark) {
            WallpaperSceneView(scene: scene).clipped()
        } else {
            Wallpaper.plainColor(isDark: isDark).color
                .overlay {
                    if let thumbnail {
                        Image(uiImage: thumbnail.image)
                            .resizable()
                            .scaledToFill()
                            .contrast(thumbnail.shift == nil ? 1 : WallpaperPhoto.Tone.contrast)
                            .brightness(thumbnail.shift ?? 0)
                    }
                }
                .clipped()
                .task(id: isDark) {
                    guard let url = wallpaper.picture(isDark: isDark) else { return }
                    let (needsTone, isDark) = (wallpaper.needsTone, isDark)
                    thumbnail = await Task.detached(priority: .utility) {
                        Self.load(url, needsTone: needsTone, isDark: isDark)
                    }.value
                }
        }
    }

    /// Reads only as much of the file as the small size needs.
    private nonisolated static func load(_ url: URL, needsTone: Bool, isDark: Bool) -> Thumbnail? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 540
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let image = UIImage(cgImage: picture)
        return Thumbnail(image: image, shift: needsTone ? WallpaperPhoto.Tone(of: image, isDark: isDark).shift : nil)
    }
}
