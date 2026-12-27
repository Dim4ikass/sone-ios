import Foundation

func testWallMotion() {
    for month in 1...12 {
        let calendar = Calendar(identifier: .gregorian)
        if let date = calendar.date(from: DateComponents(year: 2026, month: month, day: 15)) {
            check(WallpaperMotion.snowy(.scrapbookLive, at: date) == [12, 1, 2].contains(month), "Paper season")
            check(!WallpaperMotion.snowy(.aeroLive, at: date), "No snow in Aero")
        }
    }
    for design in AppDesignStyle.allCases {
        let tiles = Wallpaper.presets(for: design)
        check(tiles.count == 3 && Set(tiles).count == 3 && tiles.first == design.defaultWallpaper,
              "Wallpaper choices for \(design)")
        check(tiles.compactMap(\.liveBase).count == 1 && tiles.allSatisfy { $0.suits(design) && $0.design == design },
              "One animated choice per design")
        for tile in tiles {
            check(Wallpaper(rawValue: tile.rawValue) == tile, "Wallpaper persistence")
            if let base = tile.liveBase {
                check(base.liveBase == nil && base.design == design && base.isDrawn == tile.isDrawn,
                      "Wallpaper base remains in the same design")
            }
        }
    }
    check(Wallpaper.presets(for: .liquidGlass) == [.standard, .glassLive, .paper], "Glass presets")
    check(Wallpaper.presets(for: .blockworld) == [.blockAuto, .voxelLive, .blockCherry], "Block presets")
    check(Wallpaper.presets(for: .scrapbook) == [.scrapbookPaper, .scrapbookLive, .scrapbookPine], "Paper presets")
    check(!Wallpaper.waves.suits(.liquidGlass) && Wallpaper.photo.suits(.liquidGlass), "Legacy fallback and photo")
}
