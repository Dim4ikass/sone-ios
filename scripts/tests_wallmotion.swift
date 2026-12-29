import Foundation

func testWallMotion() {
    let groups: [[Wallpaper]] = [
        [.paper, .loopSilk, .standard], [.scrapbookPine, .scrapbookJournal, .scrapbookCollage],
        [.blockAuto, .voxelLive, .blockCherry], [.loopAurora, .silkGold, .loopKoi],
        [.aeroLive, .aeroLagoon, .aeroDuo], [.loopSakura, .neonMono, .neonRuby]
    ]
    let all = groups.flatMap { $0 }
    check(Set(all).count == 18 && all.filter(\.isAnimated).count == 6, "18 unique presets with six animated options")
    check(Set(all.compactMap(\.loopAsset)).count == 4, "Four local videos")
    for (design, expected) in zip(AppDesignStyle.allCases, groups) {
        let tiles = Wallpaper.presets(for: design)
        check(tiles == expected && tiles.first == design.defaultWallpaper, "Exact preset order for \(design)")
        check(tiles.allSatisfy { $0.design == design && $0.suits(design) && Wallpaper(rawValue: $0.rawValue) == $0 },
              "Restorable wallpaper identifiers")
        check(Wallpaper.photo.suits(design) && all.filter { $0.suits(design) } == expected, "Own photo plus three presets")
        for tile in tiles {
            check(tile.isDrawn == (tile.scene(isDark: false) != nil), "Same renderer in both appearances")
            for language in AppLanguage.allCases {
                check(!(language.strings[tile.titleKey] ?? "").isEmpty, "Localized wallpaper name")
            }
        }
    }
    let day = Wallpaper.aeroDuo.scene(isDark: false)
    let night = Wallpaper.aeroDuo.scene(isDark: true)
    check(day?.base == RGB(0xD6F4FF) && day?.tones == [RGB(0xA1E3D4)], "Two flat daytime colors")
    check(night?.base == RGB(0x072838) && night?.tones == [RGB(0x114741)], "Two flat nighttime colors")
    check(Wallpaper.aeroLive.needsTone && !Wallpaper.aeroDuo.needsTone, "Meadow correction, flat colors untouched")
}
