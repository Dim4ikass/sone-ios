import SwiftUI

/// Only user-selectable presets and the three backing scenes for Blockwelt.
enum Wallpaper: String, CaseIterable, Identifiable {
    case paper, loopSilk, standard
    case scrapbookPine, scrapbookJournal, scrapbookCollage
    case blockAuto, voxelLive, blockCherry, blockValley, blockCave, blockSnow
    case loopAurora, silkGold, loopKoi
    case aeroLive, aeroLagoon, aeroDuo
    case loopSakura, neonMono, neonRuby
    case photo

    static func presets(for design: AppDesignStyle) -> [Wallpaper] {
        switch design {
        case .liquidGlass: return [.paper, .loopSilk, .standard]
        case .scrapbook: return [.scrapbookPine, .scrapbookJournal, .scrapbookCollage]
        case .blockworld: return [.blockAuto, .voxelLive, .blockCherry]
        case .silk, .aura: return [.loopAurora, .silkGold, .loopKoi]
        case .aero: return [.aeroLive, .aeroLagoon, .aeroDuo]
        case .neon, .swiss, .milk: return [.loopSakura, .neonMono, .neonRuby]
        }
    }

    var id: String { rawValue }
    var isAnimated: Bool { self == .voxelLive || self == .aeroLive || loopAsset != nil }

    var design: AppDesignStyle? {
        switch self {
        case .standard, .paper, .loopSilk: return .liquidGlass
        case .scrapbookPine, .scrapbookJournal, .scrapbookCollage: return .scrapbook
        case .blockAuto, .blockValley, .blockCave, .blockCherry, .blockSnow, .voxelLive: return .blockworld
        case .loopAurora, .loopKoi, .silkGold: return .silk
        case .neonMono, .neonRuby, .loopSakura: return .neon
        case .aeroLagoon, .aeroDuo, .aeroLive: return .aero
        case .photo: return nil
        }
    }

    func suits(_ design: AppDesignStyle) -> Bool { self == .photo || Self.presets(for: design).contains(self) }

    var titleKey: L10nKey {
        switch self {
        case .loopSilk: return .wallpaperLoopSilk
        case .loopAurora: return .wallpaperLoopAurora
        case .loopSakura: return .wallpaperLoopSakura
        case .loopKoi: return .wallpaperLoopKoi
        case .voxelLive: return .wallpaperVoxelLive
        case .aeroLive: return .wallpaperAeroLive
        case .standard: return .wallpaperStandard
        case .paper: return .wallpaperPaper
        case .scrapbookPine: return .wallpaperScrapbookPine
        case .scrapbookJournal: return .wallpaperJournal
        case .scrapbookCollage: return .wallpaperCollage
        case .blockAuto: return .wallpaperBlockAuto
        case .blockValley: return .wallpaperBlockValley
        case .blockCave: return .wallpaperBlockCave
        case .blockCherry: return .wallpaperBlockCherry
        case .blockSnow: return .wallpaperBlockSnow
        case .silkGold: return .wallpaperSilkGold
        case .neonMono: return .wallpaperNeonMono
        case .neonRuby: return .wallpaperNeonRuby
        case .aeroLagoon: return .wallpaperLagoon
        case .aeroDuo: return .wallpaperDuo
        case .photo: return .wallpaperPhoto
        }
    }

    var accent: RGB {
        if let loopAccent { return loopAccent }
        switch self {
        case .silkGold: return RGB(0xE5A0AB)
        case .neonMono: return RGB(0xA29BFF)
        case .neonRuby: return RGB(0xAB99FF)
        case .aeroLive: return RGB(0x48CDF5)
        case .aeroLagoon, .aeroDuo: return RGB(0x2BECCE)
        case .scrapbookJournal: return RGB(0xC98A58)
        case .scrapbookCollage: return RGB(0xACA782)
        case .scrapbookPine: return RGB(0xCEA67C)
        case .blockAuto: return resolvedBlock().accent
        case .blockValley: return RGB(0x99F340)
        case .blockCave: return RGB(0x76F6FF)
        case .blockCherry: return RGB(0xFFABD7)
        case .blockSnow, .voxelLive: return RGB(0xA3D7FF)
        default: return RGB(0xA7B3C4)
        }
    }

    func resolvedBlock(at date: Date = Date(), calendar: Calendar = .current) -> Wallpaper {
        guard self == .blockAuto else { return self }
        return (6..<20).contains(calendar.component(.hour, from: date)) ? .blockValley : .blockCave
    }

    var needsTone: Bool {
        self == .aeroLive || self == .aeroLagoon || self == .scrapbookJournal || self == .scrapbookCollage
    }

    func picture(isDark: Bool) -> URL? {
        let theme = isDark ? "dark" : "light"
        let name: String
        switch self {
        case .loopSilk, .loopAurora, .loopSakura, .loopKoi:
            return loopAsset.flatMap { Bundle.main.url(forResource: $0, withExtension: "jpg") }
        case .standard: name = "studio-glass-\(theme)"
        case .scrapbookJournal: name = "studio-paper-journal"
        case .scrapbookCollage: name = "studio-paper-collage"
        case .aeroLagoon: name = "studio-aqua-lagoon"
        case .aeroLive: name = "studio-aqua-live-meadow"
        case .neonMono: name = "studio-neon-\(theme)"
        case .blockAuto: return resolvedBlock().picture(isDark: isDark)
        case .blockValley: name = "blockValley"
        case .blockCave: name = "blockCave"
        case .blockCherry: name = "blockCherry"
        case .blockSnow, .voxelLive: name = "blockSnow"
        case .paper, .scrapbookPine, .silkGold, .neonRuby, .aeroDuo, .photo: return nil
        }
        return Bundle.main.url(forResource: name, withExtension: "jpg")
    }

    /// The same colors as on Windows.
    static func plainColor(isDark: Bool) -> RGB { isDark ? RGB(0x0D0F14) : RGB(0xDFE3EA) }

    var isDrawn: Bool { scene(isDark: true) != nil }

    /// Nil unless the app draws the wallpaper.
    func scene(isDark: Bool) -> WallpaperScene? {
        switch self {
        case .paper:
            return WallpaperScene(.gradient, base: isDark ? 0x0D141C : 0xF8F9F9, tones: [isDark ? 0x364654 : 0xD3E5E9], isDark: isDark)
        case .scrapbookPine:
            return WallpaperScene(.gradient, base: isDark ? 0x211E1B : 0xFBF6EA, tones: [isDark ? 0x39312B : 0xE2D6BF], isDark: isDark)
        case .silkGold:
            return WallpaperScene(.gradient, base: isDark ? 0x241313 : 0xFFF3E8, tones: [isDark ? 0x53332E : 0xF3D0C6], isDark: isDark)
        case .aeroDuo:
            return WallpaperScene(.horizon, base: isDark ? 0x072838 : 0xD6F4FF, tones: [isDark ? 0x114741 : 0xA1E3D4], isDark: isDark)
        case .neonRuby:
            return WallpaperScene(.gradient, base: isDark ? 0x0E081D : 0xF9ECFC, tones: [isDark ? 0x451542 : 0xEBD6F7], isDark: isDark)
        default:
            return nil
        }
    }
}

/// A wallpaper that the app draws itself, see `WallpaperSceneView`.
struct WallpaperScene: Equatable {
    enum Kind { case gradient, horizon }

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
        let places: [Double] = isDark ? [0, 0.4] : [0.4, 1]
        let colors = places.map { curve.color(at: $0).rgb }
        if let first = tones.first {
            return WallpaperScene(kind: kind, base: base.mixed(with: colors[0], amount: 0.32),
                                  tones: [first.mixed(with: colors[1], amount: 0.32)], isDark: isDark)
        }
        return WallpaperScene(kind: kind, base: colors[0], tones: Array(colors.dropFirst()) + Array(tones.dropFirst(colors.count - 1)), isDark: isDark)
    }
}
