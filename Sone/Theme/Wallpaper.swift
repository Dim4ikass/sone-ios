import SwiftUI

enum Wallpaper: String, CaseIterable, Identifiable {
    // Pictures of the Windows version, one for each theme.
    case standard, waves, liquidSilk, geometry, aurora, paper
    /// One quiet color.
    case plain
    // Drawn by the app itself.
    case graphite, silk, dunes, moss
    /// The user's own picture, see `WallpaperPhotoStore`.
    case photo

    static let presets: [Wallpaper] = allCases.filter { $0 != .photo }

    var id: String { rawValue }

    var titleKey: L10nKey {
        switch self {
        case .standard: return .wallpaperStandard
        case .waves: return .wallpaperWaves
        case .liquidSilk: return .wallpaperLiquidSilk
        case .geometry: return .wallpaperGeometry
        case .aurora: return .wallpaperAurora
        case .paper: return .wallpaperPaper
        case .plain: return .wallpaperPlain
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
        case .silk: return RGB(0x5DB3C7)
        case .dunes: return RGB(0xDDA26A)
        case .moss: return RGB(0x8BBB92)
        case .aurora: return RGB(0xA79BE0)
        default: return RGB(0xA7B3C4)
        }
    }

    /// Picture in the bundle. Nil for wallpapers that the app draws.
    func picture(isDark: Bool) -> URL? {
        let name: String
        switch self {
        case .standard, .waves, .geometry, .aurora: name = rawValue
        case .liquidSilk: name = "silk"
        // Layers of paper exist only in black, the light theme gets the standard picture.
        case .paper: name = isDark ? rawValue : Wallpaper.standard.rawValue
        case .plain, .graphite, .silk, .dunes, .moss, .photo: return nil
        }
        return Bundle.main.url(forResource: "wallpaper-\(name)-\(isDark ? "dark" : "light")", withExtension: "jpg")
    }

    /// The same colors as on Windows.
    static func plainColor(isDark: Bool) -> RGB { isDark ? RGB(0x0D0F14) : RGB(0xDFE3EA) }

    /// Nil unless the app draws the wallpaper.
    func palette(isDark: Bool) -> WallpaperPalette? {
        switch self {
        case .graphite:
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
        default:
            return nil
        }
    }
}

/// Three tones of one hue. Everything a drawn preset consists of is mixed from them.
struct WallpaperPalette: Equatable {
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

    private init(base: RGB, middle: RGB, light: RGB, hasRidges: Bool) {
        self.base = base
        self.middle = middle
        self.light = light
        self.hasRidges = hasRidges
    }

    /// The same drawing in the colors of a cover.
    func repainted(_ curve: ToneCurve, isDark: Bool) -> WallpaperPalette {
        let places = isDark ? [0.06, 0.3, 0.66] : [0.28, 0.55, 0.92]
        let tones = places.map { curve.color(at: $0).rgb }
        return WallpaperPalette(base: tones[0], middle: tones[1], light: tones[2], hasRidges: hasRidges)
    }
}
