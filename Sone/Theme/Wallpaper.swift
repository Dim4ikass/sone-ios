import SwiftUI

enum Wallpaper: String, CaseIterable, Identifiable {
    case graphite
    case silk
    case dunes
    case moss
    /// The user's own picture, see `WallpaperPhotoStore`.
    case photo

    static let presets: [Wallpaper] = [.graphite, .silk, .dunes, .moss]

    var id: String { rawValue }

    var titleKey: L10nKey {
        switch self {
        case .graphite: return .wallpaperGraphite
        case .silk: return .wallpaperSilk
        case .dunes: return .wallpaperDunes
        case .moss: return .wallpaperMoss
        case .photo: return .wallpaperPhoto
        }
    }

    /// Hue of the preset. `ThemeManager` adapts the lightness to the theme.
    var accent: RGB {
        switch self {
        case .graphite, .photo: return RGB(0xA7B3C4)
        case .silk: return RGB(0x5DB3C7)
        case .dunes: return RGB(0xDDA26A)
        case .moss: return RGB(0x8BBB92)
        }
    }

    func palette(for scheme: ColorScheme) -> WallpaperPalette {
        let isDark = scheme == .dark
        switch self {
        case .graphite, .photo:
            return isDark
                ? WallpaperPalette(base: 0x0C0D10, middle: 0x191C21, light: 0x343A44, hasRidges: false)
                : WallpaperPalette(base: 0xE2E5EA, middle: 0xEFF1F4, light: 0xFFFFFF, hasRidges: false)
        case .silk:
            return isDark
                ? WallpaperPalette(base: 0x07141B, middle: 0x0E2C38, light: 0x1F5E70, hasRidges: true)
                : WallpaperPalette(base: 0xC9E0E6, middle: 0xDFEEF2, light: 0xF7FCFD, hasRidges: true)
        case .dunes:
            return isDark
                ? WallpaperPalette(base: 0x150E0A, middle: 0x2E1E14, light: 0x6A4529, hasRidges: true)
                : WallpaperPalette(base: 0xEBD8C1, middle: 0xF4E7D7, light: 0xFFFAF3, hasRidges: true)
        case .moss:
            return isDark
                ? WallpaperPalette(base: 0x0A110C, middle: 0x16261C, light: 0x335240, hasRidges: false)
                : WallpaperPalette(base: 0xD5E2D4, middle: 0xE6EFE5, light: 0xFAFDF9, hasRidges: false)
        }
    }
}

/// Three tones of one hue. Everything a preset draws is mixed from them.
struct WallpaperPalette {
    let base: RGB
    let middle: RGB
    let light: RGB
    let hasRidges: Bool

    init(base: UInt32, middle: UInt32, light: UInt32, hasRidges: Bool) {
        self.base = RGB(base)
        self.middle = RGB(middle)
        self.light = RGB(light)
        self.hasRidges = hasRidges
    }
}
