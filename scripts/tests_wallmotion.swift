import Foundation

func testWallMotion() {
    let distances: [CGFloat] = [-10, 0, 3, 6, 9, 12, 80, 900]
    check(distances.map { ScrollHeader.visibility(at: $0) } == [1, 1, 0.75, 0.5, 0.25, 0, 0, 0],
          "pinned controls: title fades on the first movement and stays hidden above long lists")
    check(ScrollHeader.visibility(at: 0.5) < 1 && ScrollHeader.visibility(at: 11.5) > 0,
          "pinned controls: title follows subpoint motion in both directions")
    let shortLabels: [L10nKey] = [
        .soundGroup, .studioPlayback, .qualityGroup, .carGroup, .transitionGroup,
        .normalization, .normalizationHint, .autoplay, .autoplayHint, .sleepTimer, .gapless, .gaplessHint,
        .crossfade, .crossfadeHint, .speedPitch, .speedPitchHint, .qualityWiFi, .qualityCellular,
        .downloadsOnlyWiFi, .downloadsOnlyWiFiHint, .carAutomatic, .carAutomaticHint, .wallpaperSharp, .wallpaperBlurred
    ]
    for language in AppLanguage.allCases {
        check(shortLabels.allSatisfy { key in
            let count = language.strings[key]?.split(separator: " ").count ?? 0
            return (1...5).contains(count)
        }, "sound and appearance: short localized labels for \(language)")
    }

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
