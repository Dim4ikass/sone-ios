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
    @Published private var trackAccent: RGB?

    private let defaults: UserDefaults
    private var accentTask: Task<Void, Never>?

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

    // MARK: - Accent

    /// Takes the color from the artwork. Tracks without artwork use the color of the wallpaper.
    func updateAccent(from artwork: UIImage?) {
        accentTask?.cancel()
        guard let artwork else {
            trackAccent = nil
            return
        }
        accentTask = Task { [weak self] in
            let accent = await Task.detached(priority: .utility) {
                ColorSampler.sample(artwork)?.accent
            }.value
            guard !Task.isCancelled else { return }
            self?.trackAccent = accent
        }
    }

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
        if let trackAccent { return trackAccent }
        if wallpaper == .photo, let accent = photo?.accent { return accent }
        return wallpaper.accent
    }
}
