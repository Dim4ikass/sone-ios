import SwiftUI
import UIKit

/// Appearance, wallpaper and the accent color that follows the track or the wallpaper.
@MainActor
final class ThemeManager: ObservableObject {
    private enum StorageKey {
        static let appearance = "settings.appearance"
        static let wallpaper = "settings.wallpaper"
    }

    @Published var appearance: Appearance {
        didSet {
            defaults.set(appearance.rawValue, forKey: StorageKey.appearance)
            applyAppearance()
        }
    }

    @Published var wallpaper: Wallpaper {
        didSet { defaults.set(wallpaper.rawValue, forKey: StorageKey.wallpaper) }
    }

    @Published private(set) var photo: WallpaperPhoto?
    /// Colors of the current cover. Nil without one.
    @Published private var cover: ColorSampler.Result?

    private let defaults: UserDefaults
    private var coverTask: Task<Void, Never>?
    /// Every cover is measured only once per launch.
    private var samples: [String: ColorSampler.Result] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = defaults.string(forKey: StorageKey.appearance).flatMap(Appearance.init(rawValue:)) ?? .dark
        wallpaper = defaults.string(forKey: StorageKey.wallpaper).flatMap(Wallpaper.init(rawValue:)) ?? .graphite
    }

    // MARK: - Appearance

    /// Overrides the style of the windows. Unlike `preferredColorScheme(nil)`, this also switches
    /// open sheets back to the system style at once.
    func applyAppearance() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.overrideUserInterfaceStyle = appearance.interfaceStyle
            }
        }
    }

    // MARK: - Wallpaper photo

    func loadPhoto() async {
        guard photo == nil else { return }
        photo = await Task.detached(priority: .userInitiated) {
            WallpaperPhotoStore.load()
        }.value
        if photo == nil, wallpaper == .photo {
            wallpaper = .graphite
        }
    }

    func setPhoto(from data: Data) async throws {
        photo = try await Task.detached(priority: .userInitiated) {
            try WallpaperPhotoStore.save(data)
        }.value
        wallpaper = .photo
    }

    // MARK: - Colors of the cover

    /// Background of the player. Nil without a cover, the player then shows the wallpaper.
    var coverPalette: CoverPalette? { cover?.palette }

    /// Tracks without artwork use the color of the wallpaper.
    func clearCover() {
        coverTask?.cancel()
        cover = nil
    }

    /// Takes the colors from the artwork, away from the main thread.
    /// - Parameter key: Names the picture, so that its colors can be found again.
    func updateCover(_ artwork: UIImage, key: String) {
        coverTask?.cancel()
        if let known = samples[key] {
            cover = known
            return
        }
        coverTask = Task { [weak self] in
            let sample = await Task.detached(priority: .userInitiated) { ColorSampler.sample(artwork) }.value
            guard !Task.isCancelled, let self else { return }
            samples[key] = sample
            cover = sample
        }
    }

    // MARK: - Accent

    /// Always readable on the surfaces of the given theme.
    func accent(for scheme: ColorScheme) -> Color {
        readableAccent(for: scheme).color
    }

    /// Text and icons on top of a surface filled with the accent color.
    func onAccent(for scheme: ColorScheme) -> Color {
        let accent = readableAccent(for: scheme)
        return accent.contrast(with: .black) >= accent.contrast(with: .white) ? .black : .white
    }

    private func readableAccent(for scheme: ColorScheme) -> RGB {
        let surface = scheme == .dark ? RGB(0x23262C) : RGB(0xE6E9ED)
        return baseAccent.readable(on: surface)
    }

    private var baseAccent: RGB {
        if let accent = cover?.accent { return accent }
        if wallpaper == .photo, let accent = photo?.accent { return accent }
        return wallpaper.accent
    }
}
