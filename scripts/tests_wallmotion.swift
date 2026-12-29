import Foundation

func testWallMotion() {
    for design in AppDesignStyle.allCases {
        let tiles = Wallpaper.presets(for: design)
        check(tiles.count == 3 && Set(tiles).count == 3 && tiles.first == design.defaultWallpaper,
              "Wallpaper choices for \(design)")
        check(tiles.compactMap(\.liveBase).count == 1 && tiles.allSatisfy { $0.suits(design) && $0.design == design },
              "One animated choice per design")
        if design != .blockworld {
            check(!tiles[0].isDrawn && !tiles[1].isDrawn, "Separate artwork for still and live")
            for dark in [true, false] {
                check(tiles[2].scene(isDark: dark)?.tones.count == 1, "Two-color low-power gradient")
            }
        }
        for tile in tiles {
            check(Wallpaper(rawValue: tile.rawValue) == tile, "Wallpaper persistence")
            if let base = tile.liveBase {
                check(base.liveBase == nil && base.design == design && base.isDrawn == tile.isDrawn,
                      "Wallpaper base remains in the same design")
            }
        }
    }
    check(Wallpaper.aeroLive.needsTone && !Wallpaper.aeroMeadow.needsTone, "Only the shared Aero meadow gets theme correction")
    check(Wallpaper.presets(for: .liquidGlass) == [.standard, .glassLive, .paper], "Glass presets")
    check(Wallpaper.presets(for: .blockworld) == [.blockAuto, .voxelLive, .blockCherry], "Block presets")
    check(Wallpaper.presets(for: .scrapbook) == [.scrapbookPaper, .scrapbookLive, .scrapbookPine], "Paper presets")
    check(!Wallpaper.waves.suits(.liquidGlass) && Wallpaper.photo.suits(.liquidGlass), "Legacy fallback and photo")
}
