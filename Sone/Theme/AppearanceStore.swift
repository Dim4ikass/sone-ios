import Combine
import SwiftUI
import UIKit

/// What `WallpaperView` shows. Pictures are finished here, so that drawing them costs nothing.
struct WallpaperLook: Equatable {
    enum Content: Equatable {
        case picture(UIImage)
        /// The user's photo in its own colors. The view tones it, so that text stays readable.
        case photo(WallpaperPhoto)
        case drawing(WallpaperPalette)
        case color(RGB)
    }

    /// Changes with every new look and starts the cross-fade.
    let id: Int
    let content: Content

    static func == (left: WallpaperLook, right: WallpaperLook) -> Bool { left.id == right.id }
}

/// The background of the app: a built-in wallpaper or a photo, on request replaced by the colors of the current cover.
@MainActor
final class AppearanceStore: ObservableObject {
    private enum StorageKey {
        static let wallpaper = "settings.wallpaper"
        static let isAdaptive = "settings.adaptiveWallpaper"
    }

    @Published var wallpaper: Wallpaper {
        didSet {
            guard wallpaper != oldValue else { return }
            defaults.set(wallpaper.rawValue, forKey: StorageKey.wallpaper)
            updateAccent()
            render()
        }
    }

    /// While a track with a cover is loaded, `AppBackground` shows a moving gradient in its colors.
    @Published var isAdaptive: Bool {
        didSet { defaults.set(isAdaptive, forKey: StorageKey.isAdaptive) }
    }

    @Published private(set) var photo: WallpaperPhoto?
    @Published private(set) var look: WallpaperLook
    /// Color of the wallpaper itself, for tracks without a cover.
    @Published private(set) var accent: RGB

    private let defaults: UserDefaults
    private var isDark = true
    private var renderTask: Task<Void, Never>?
    private var isPhotoLoaded = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let wallpaper = defaults.string(forKey: StorageKey.wallpaper).flatMap(Wallpaper.init(rawValue:)) ?? .standard
        self.wallpaper = wallpaper
        isAdaptive = defaults.object(forKey: StorageKey.isAdaptive) as? Bool ?? true
        accent = wallpaper.accent
        look = WallpaperLook(id: 0, content: .color(Wallpaper.plainColor(isDark: true)))
    }

    // MARK: - Input

    /// The first call paints the first wallpaper.
    func show(_ scheme: ColorScheme) {
        guard look.id == 0 || isDark != (scheme == .dark) else { return }
        isDark = scheme == .dark
        render()
    }

    // MARK: - Photo

    func loadPhoto() async {
        guard !isPhotoLoaded else { return }
        let stored = await Task.detached(priority: .userInitiated) { WallpaperPhotoStore.load() }.value
        // The user may have picked a new one in the meantime.
        guard !isPhotoLoaded else { return }
        isPhotoLoaded = true
        photo = stored
        guard wallpaper == .photo else { return }
        if stored == nil { wallpaper = .standard } else { photoChanged() }
    }

    func setPhoto(from data: Data) async throws {
        photo = try await Task.detached(priority: .userInitiated) { try WallpaperPhotoStore.save(data) }.value
        isPhotoLoaded = true
        if wallpaper == .photo { photoChanged() } else { wallpaper = .photo }
    }

    /// Back to the standard wallpaper. The photo is deleted.
    func reset() {
        WallpaperPhotoStore.delete()
        isPhotoLoaded = true
        photo = nil
        wallpaper = .standard
    }

    private func photoChanged() {
        updateAccent()
        render()
    }

    private func updateAccent() {
        let own = wallpaper == .photo ? photo?.accent : nil
        accent = own ?? wallpaper.accent
    }

    // MARK: - Painting

    private func render() {
        renderTask?.cancel()
        // Until the photo is there, the background keeps its color.
        if wallpaper == .photo, photo == nil { return }
        let (wallpaper, photo, isDark) = (wallpaper, photo, isDark)
        renderTask = Task { [weak self] in
            let content = await Task.detached(priority: .userInitiated) {
                WallpaperPainter.paint(wallpaper, photo: photo, isDark: isDark)
            }.value
            guard !Task.isCancelled, let self else { return }
            look = WallpaperLook(id: look.id + 1, content: content)
        }
    }
}

/// Runs off the main thread.
private enum WallpaperPainter {
    static func paint(_ wallpaper: Wallpaper, photo: WallpaperPhoto?, isDark: Bool) -> WallpaperLook.Content {
        if let palette = wallpaper.palette(isDark: isDark) { return .drawing(palette) }
        if wallpaper == .photo, let photo { return .photo(photo) }
        if let url = wallpaper.picture(isDark: isDark), let image = UIImage(contentsOfFile: url.path) {
            // Decoded here, otherwise the main thread would do it in the first frame.
            return .picture(image.preparingForDisplay() ?? image)
        }
        return .color(Wallpaper.plainColor(isDark: isDark))
    }
}
