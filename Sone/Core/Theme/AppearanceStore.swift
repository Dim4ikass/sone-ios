import Combine
import SwiftUI
import UIKit

/// What `WallpaperView` shows. Pictures are finished here, so that drawing them costs nothing.
struct WallpaperLook: Equatable {
    enum Content {
        case picture(UIImage)
        /// The user's photo. The view shows the part that was chosen, see `WallpaperCrop`.
        case photo(UIImage)
        case drawing(WallpaperPalette)
        case color(RGB)
    }

    /// Changes with every new look and starts the cross-fade.
    let id: Int
    let content: Content

    static func == (left: WallpaperLook, right: WallpaperLook) -> Bool { left.id == right.id }
}

/// The background of the app: a built-in wallpaper or a photo, on request in the colors of the current cover.
@MainActor
final class AppearanceStore: ObservableObject {
    private enum StorageKey {
        static let wallpaper = "settings.wallpaper"
        static let isAdaptive = "settings.adaptiveWallpaper"
        static let smoothing = "settings.wallpaperSmoothing"
        static let crop = "settings.wallpaperCrop"
    }

    @Published var wallpaper: Wallpaper {
        didSet {
            guard wallpaper != oldValue else { return }
            defaults.set(wallpaper.rawValue, forKey: StorageKey.wallpaper)
            updateAccent()
            render()
        }
    }

    /// Repaints the wallpaper in the colors of the cover while a track with one is loaded.
    @Published var isAdaptive: Bool {
        didSet {
            defaults.set(isAdaptive, forKey: StorageKey.isAdaptive)
            if isAdaptive != oldValue, tones != nil { render() }
        }
    }

    @Published var smoothing: WallpaperSmoothing {
        didSet {
            defaults.set(smoothing.rawValue, forKey: StorageKey.smoothing)
            if smoothing != oldValue { render() }
        }
    }

    @Published private(set) var photo: WallpaperPhoto?
    /// The part of the photo that is shown.
    @Published private(set) var crop: WallpaperCrop
    @Published private(set) var look: WallpaperLook
    /// Color of the wallpaper itself, for tracks without a cover.
    @Published private(set) var accent: RGB

    private let defaults: UserDefaults
    private let painter = WallpaperPainter()
    private var isDark = true
    private var tones: CoverTones?
    private var renderTask: Task<Void, Never>?
    private var isPhotoLoaded = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let wallpaper = defaults.string(forKey: StorageKey.wallpaper).flatMap(Wallpaper.init(rawValue:)) ?? .standard
        self.wallpaper = wallpaper
        isAdaptive = defaults.object(forKey: StorageKey.isAdaptive) as? Bool ?? true
        smoothing = defaults.string(forKey: StorageKey.smoothing).flatMap(WallpaperSmoothing.init(rawValue:)) ?? .light
        crop = defaults.data(forKey: StorageKey.crop)
            .flatMap { try? JSONDecoder().decode(WallpaperCrop.self, from: $0) } ?? WallpaperCrop()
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

    /// Colors of the current cover. Nil without one.
    func show(_ tones: CoverTones?) {
        guard tones != self.tones else { return }
        self.tones = tones
        // Somebody who skips through a list does not need every wallpaper on the way.
        if isAdaptive { render(after: .milliseconds(180)) }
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

    func setPhoto(_ image: UIImage, crop: WallpaperCrop) async throws {
        photo = try await Task.detached(priority: .userInitiated) { try WallpaperPhotoStore.save(image) }.value
        isPhotoLoaded = true
        setCrop(crop)
        if wallpaper == .photo { photoChanged() } else { wallpaper = .photo }
    }

    func setCrop(_ crop: WallpaperCrop) {
        self.crop = crop
        defaults.set(try? JSONEncoder().encode(crop), forKey: StorageKey.crop)
    }

    /// Back to the standard wallpaper. The photo is deleted.
    func reset() {
        WallpaperPhotoStore.delete()
        isPhotoLoaded = true
        photo = nil
        wallpaper = .standard
    }

    /// Everything as after installing.
    func resetAll() {
        reset()
        isAdaptive = true
        smoothing = .light
        setCrop(WallpaperCrop())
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

    private func render(after delay: Duration = .zero) {
        renderTask?.cancel()
        renderTask = Task { [weak self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled, let self else { return }
            // Until the photo is there, the background keeps its color.
            if wallpaper == .photo, photo == nil { return }
            let content = await painter.paint(WallpaperPainter.Request(
                wallpaper: wallpaper,
                photo: photo,
                isDark: isDark,
                smoothing: smoothing,
                tones: isAdaptive ? tones : nil
            ))
            guard !Task.isCancelled else { return }
            look = WallpaperLook(id: look.id + 1, content: content)
        }
    }
}
