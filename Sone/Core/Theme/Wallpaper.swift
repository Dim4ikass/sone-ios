import SwiftUI

/// Every design has wallpapers of its own. Only the user's photo goes with all of them.
enum Wallpaper: String, CaseIterable, Identifiable {
    // Stored identifiers preserve the selected slot across artwork updates.
    case standard, waves, liquidSilk, geometry, aurora, paper
    // Aura: drawn by the app.
    case auraAmber, auraSilver, auraSunset
    /// Always in the colors of the current cover.
    case auraCover
    // Swiss: two drawings and a photo.
    case swissGrid, swissMono, swissWaves
    case scrapbookPaper, scrapbookPine, scrapbookCity
    // Blockworld: automatic follows local time, the other five stay fixed.
    case blockAuto, blockValley, blockCave, blockCherry, blockSnow, blockLava
    case silkIce, silkGold, neonMono, neonRuby, aeroMeadow, aeroOcean, milkPetal, milkPearl
    case glassLive, scrapbookLive, voxelLive, silkLive, neonLive, aeroLive
    case photo

    static func presets(for design: AppDesignStyle) -> [Wallpaper] {
        switch design {
        case .liquidGlass: return [.standard, .glassLive, .paper]
        case .scrapbook: return [.scrapbookPaper, .scrapbookLive, .scrapbookPine]
        case .blockworld: return [.blockAuto, .voxelLive, .blockCherry]
        case .silk: return [.silkIce, .silkLive, .silkGold]
        case .neon: return [.neonMono, .neonLive, .neonRuby]
        case .aero: return [.aeroMeadow, .aeroLive, .aeroOcean]
        case .milk, .swiss, .aura: return allCases.filter { $0.design == design }
        }
    }

    var liveBase: Wallpaper? {
        switch self {
        case .glassLive: return .aurora
        case .scrapbookLive: return .scrapbookPaper
        case .voxelLive: return .blockSnow
        case .silkLive: return .silkIce
        case .neonLive: return .neonMono
        case .aeroLive: return .aeroMeadow
        default: return nil
        }
    }

    var id: String { rawValue }

    /// Nil for the user's photo.
    var design: AppDesignStyle? {
        switch self {
        case .standard, .waves, .liquidSilk, .geometry, .aurora, .paper, .glassLive: return .liquidGlass
        case .auraAmber, .auraSilver, .auraSunset, .auraCover: return .aura
        case .swissGrid, .swissMono, .swissWaves: return .swiss
        case .scrapbookPaper, .scrapbookPine, .scrapbookCity, .scrapbookLive: return .scrapbook
        case .blockAuto, .blockValley, .blockCave, .blockCherry, .blockSnow, .blockLava, .voxelLive: return .blockworld
        case .silkIce, .silkGold, .silkLive: return .silk
        case .neonMono, .neonRuby, .neonLive: return .neon
        case .aeroMeadow, .aeroOcean, .aeroLive: return .aero
        case .milkPetal, .milkPearl: return .milk
        case .photo: return nil
        }
    }

    func suits(_ design: AppDesignStyle) -> Bool { self == .photo || Self.presets(for: design).contains(self) }

    var titleKey: L10nKey {
        switch self {
        case .scrapbookLive: return .wallpaperScrapbookLive
        case .voxelLive: return .wallpaperVoxelLive
        case .silkLive: return .wallpaperSilkLive
        case .neonLive: return .wallpaperNeonLive
        case .aeroLive: return .wallpaperAeroLive
        case .standard: return .wallpaperStandard
        case .waves: return .wallpaperWaves
        case .liquidSilk: return .wallpaperLiquidSilk
        case .geometry: return .wallpaperGeometry
        case .aurora, .glassLive: return .wallpaperAurora
        case .paper: return .wallpaperPaper
        case .auraAmber: return .wallpaperAuraAmber
        case .auraSilver: return .wallpaperAuraSilver
        case .auraSunset: return .wallpaperAuraSunset
        case .auraCover: return .wallpaperAuraCover
        case .swissGrid: return .wallpaperSwissGrid
        case .swissMono: return .wallpaperSwissMono
        case .swissWaves: return .wallpaperSwissWaves
        case .scrapbookPaper: return .wallpaperScrapbookPaper
        case .scrapbookPine: return .wallpaperScrapbookPine
        case .scrapbookCity: return .wallpaperScrapbookCity
        case .blockAuto: return .wallpaperBlockAuto
        case .blockValley: return .wallpaperBlockValley
        case .blockCave: return .wallpaperBlockCave
        case .blockCherry: return .wallpaperBlockCherry
        case .blockSnow: return .wallpaperBlockSnow
        case .blockLava: return .wallpaperBlockLava
        case .silkIce: return .wallpaperSilkIce
        case .silkGold: return .wallpaperSilkGold
        case .neonMono: return .wallpaperNeonMono
        case .neonRuby: return .wallpaperNeonRuby
        case .aeroMeadow: return .wallpaperAeroMeadow
        case .aeroOcean: return .wallpaperAeroOcean
        case .milkPetal: return .wallpaperMilkPetal
        case .milkPearl: return .wallpaperMilkPearl
        case .photo: return .wallpaperPhoto
        }
    }

    /// Hue of the preset. `ThemeManager` adapts the lightness to the theme.
    var accent: RGB {
        if let liveBase { return liveBase.accent }
        switch self {
        case .silkIce: return RGB(0xEBA780)
        case .silkGold: return RGB(0xE5A0AB)
        case .neonMono: return RGB(0xA29BFF)
        case .neonRuby: return RGB(0xAB99FF)
        case .aeroMeadow: return RGB(0x48CDF5)
        case .aeroOcean: return RGB(0x2BECCE)
        case .milkPetal: return RGB(0xB29ADC)
        case .milkPearl: return RGB(0x8BB2CB)
        case .aurora: return RGB(0xA79BE0)
        case .auraAmber: return RGB(0xE59A45)
        case .auraSilver: return RGB(0xA9BACD)
        case .auraSunset: return RGB(0xEA6B9C)
        case .auraCover: return RGB(0x86A2E8)
        case .swissGrid, .swissMono, .swissWaves: return RGB(0xE4392E)
        case .scrapbookPaper, .scrapbookCity: return RGB(0xC98A58)
        case .scrapbookPine: return RGB(0xCEA67C)
        case .blockAuto: return resolvedBlock().accent
        case .blockValley: return RGB(0x99F340)
        case .blockCave: return RGB(0x76F6FF)
        case .blockCherry: return RGB(0xFFABD7)
        case .blockSnow: return RGB(0xA3D7FF)
        case .blockLava: return RGB(0xFF9244)
        default: return RGB(0xA7B3C4)
        }
    }

    var followsCover: Bool { self == .auraCover }
    /// Keep monochrome and block scenes recognizable even with adaptive colors on.
    var keepsColors: Bool { self == .swissMono || design == .blockworld || (design?.isStudio == true && design != .silk) }

    func resolvedBlock(at date: Date = Date(), calendar: Calendar = .current) -> Wallpaper {
        guard self == .blockAuto else { return self }
        return (6..<20).contains(calendar.component(.hour, from: date)) ? .blockValley : .blockCave
    }

    /// One photo for both themes. It is made darker or brighter, so that text stays readable.
    var needsTone: Bool {
        if let liveBase { return self == .aeroLive || liveBase.needsTone }
        switch self {
        case .swissWaves, .scrapbookCity, .milkPetal, .milkPearl: return true
        default: return false
        }
    }

    /// Picture in the bundle. Nil for wallpapers that the app draws.
    func picture(isDark: Bool) -> URL? {
        let theme = isDark ? "dark" : "light"
        let name: String
        switch self {
        case .standard: name = "studio-glass-\(theme)"
        case .aurora, .glassLive: name = "studio-glass-live-\(theme)"
        case .scrapbookPaper: name = "studio-paper-\(theme)"
        case .scrapbookLive: name = "studio-paper-live-\(theme)"
        case .silkIce: name = "studio-silk-\(theme)"
        case .silkLive: name = "studio-silk-live-\(theme)"
        case .aeroMeadow: name = "studio-aqua-\(theme)"
        case .aeroLive: name = "studio-aqua-live-meadow"
        case .neonMono: name = "studio-neon-\(theme)"
        case .neonLive: name = "studio-neon-live-\(theme)"
        case .voxelLive: return liveBase?.picture(isDark: isDark)
        // Keep old preference IDs readable without packaging a second catalog.
        case .waves, .geometry: return Wallpaper.standard.picture(isDark: isDark)
        case .liquidSilk, .milkPetal: return Wallpaper.silkIce.picture(isDark: isDark)
        case .swissWaves, .milkPearl: return Wallpaper.neonMono.picture(isDark: isDark)
        case .scrapbookCity: return Wallpaper.scrapbookPaper.picture(isDark: isDark)
        case .paper, .scrapbookPine, .silkGold, .neonRuby, .aeroOcean: return nil
        case .blockAuto: return resolvedBlock().picture(isDark: isDark)
        case .blockValley: name = "blockValley"
        case .blockCave: name = "blockCave"
        case .blockCherry: name = "blockCherry"
        case .blockSnow: name = "blockSnow"
        case .blockLava: name = "blockLava"
        case .auraAmber, .auraSilver, .auraSunset, .auraCover, .swissGrid, .swissMono, .photo: return nil
        }
        return Bundle.main.url(forResource: name, withExtension: "jpg")
    }

    /// The same colors as on Windows.
    static func plainColor(isDark: Bool) -> RGB { isDark ? RGB(0x0D0F14) : RGB(0xDFE3EA) }

    var isDrawn: Bool { scene(isDark: true) != nil }

    /// Nil unless the app draws the wallpaper.
    func scene(isDark: Bool) -> WallpaperScene? {
        if let liveBase { return liveBase.scene(isDark: isDark) }
        switch self {
        case .paper:
            return WallpaperScene(.gradient, base: isDark ? 0x0D141C : 0xF8F9F9, tones: [isDark ? 0x364654 : 0xD3E5E9], isDark: isDark)
        case .scrapbookPine:
            return WallpaperScene(.gradient, base: isDark ? 0x211E1B : 0xFBF6EA, tones: [isDark ? 0x39312B : 0xE2D6BF], isDark: isDark)
        case .silkGold:
            return WallpaperScene(.gradient, base: isDark ? 0x241313 : 0xFFF3E8, tones: [isDark ? 0x53332E : 0xF3D0C6], isDark: isDark)
        case .aeroOcean:
            return WallpaperScene(.gradient, base: isDark ? 0x061C39 : 0xD4F6F4, tones: [isDark ? 0x175264 : 0xC5DDF9], isDark: isDark)
        case .neonRuby:
            return WallpaperScene(.gradient, base: isDark ? 0x0E081D : 0xF9ECFC, tones: [isDark ? 0x451542 : 0xEBD6F7], isDark: isDark)
        case .auraAmber:
            return isDark
                ? WallpaperScene(.aura, base: 0x120B07, tones: [0xC4691F, 0x7E2F14, 0xE7A648], isDark: true)
                : WallpaperScene(.aura, base: 0xF7EEE3, tones: [0xF3C48B, 0xEDAE90, 0xFCE2AE], isDark: false)
        case .auraSilver:
            return isDark
                ? WallpaperScene(.aura, base: 0x0B0D11, tones: [0x72849B, 0x374559, 0xB4C3D4], isDark: true)
                : WallpaperScene(.aura, base: 0xEBEFF4, tones: [0xC3D2E4, 0xD8DFEB, 0xFFFFFF], isDark: false)
        case .auraSunset:
            return isDark
                ? WallpaperScene(.aura, base: 0x0E0716, tones: [0xC93570, 0x5A2DB4, 0xEE6E3C], isDark: true)
                : WallpaperScene(.aura, base: 0xF8EDF4, tones: [0xF6AFCB, 0xCBB6F5, 0xFCC8A8], isDark: false)
        case .auraCover:
            return isDark
                ? WallpaperScene(.aura, base: 0x0A0C13, tones: [0x3F5EAE, 0x5B3F97, 0x2F878E], isDark: true)
                : WallpaperScene(.aura, base: 0xECEFF6, tones: [0xB7C9F1, 0xD1C3EF, 0xB6DEDF], isDark: false)
        case .swissGrid:
            return isDark
                ? WallpaperScene(.grid, base: 0x0F0F10, tones: [0xFFFFFF], isDark: true)
                : WallpaperScene(.grid, base: 0xF3F3F1, tones: [0x000000], isDark: false)
        case .swissMono:
            return WallpaperScene(.gradient, base: isDark ? 0x050506 : 0xC9C9CB, tones: [isDark ? 0x3A3A3D : 0xFFFFFF], isDark: isDark)
        default:
            return nil
        }
    }
}

/// A wallpaper that the app draws itself, see `WallpaperSceneView`.
struct WallpaperScene: Equatable {
    enum Kind {
        /// Glowing spheres in all tones.
        case aura
        /// A plain sheet with a fine grid in the first tone.
        case grid
        /// From the first tone down to the base.
        case gradient
        /// Legacy paper scene rendered as a smooth gradient.
        case paper
    }

    let kind: Kind
    let base: RGB
    let tones: [RGB]
    let isDark: Bool

    init(_ kind: Kind, base: UInt32, tones: [UInt32], isDark: Bool) {
        self.init(kind: kind, base: RGB(base), tones: tones.map { RGB($0) }, isDark: isDark)
    }

    private init(kind: Kind, base: RGB, tones: [RGB], isDark: Bool) {
        self.kind = kind
        self.base = base
        self.tones = tones
        self.isDark = isDark
    }

    /// The same drawing in the colors of a cover.
    func repainted(_ curve: ToneCurve) -> WallpaperScene {
        // Places on the curve, 0 is the shadow and 1 the highlight: first the base, then the tones. The ink of the grid
        // and of the paper has no place, it stays as it is.
        let places: [Double]
        switch kind {
        case .aura: places = isDark ? [0.02, 0.6, 0.34, 0.86] : [0.88, 0.42, 0.2, 0.62]
        case .grid: places = isDark ? [0.03] : [0.94]
        case .gradient: places = isDark ? [0, 0.4] : [0.4, 1]
        case .paper: places = isDark ? [0.08, 0.26] : [0.72, 0.95]
        }
        let colors = places.map { curve.color(at: $0).rgb }
        if case .gradient = kind, let first = tones.first {
            return WallpaperScene(kind: kind, base: base.mixed(with: colors[0], amount: 0.32),
                                  tones: [first.mixed(with: colors[1], amount: 0.32)], isDark: isDark)
        }
        return WallpaperScene(kind: kind, base: colors[0], tones: Array(colors.dropFirst()) + Array(tones.dropFirst(colors.count - 1)), isDark: isDark)
    }
}
