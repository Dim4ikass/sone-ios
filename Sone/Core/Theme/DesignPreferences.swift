import Foundation

extension AppearanceStore {
    enum StorageKey {
        static let design = "settings.design"
        static let wallpaper = "settings.wallpaper"
        static let isAdaptive = "settings.adaptiveWallpaper"
        static let blurred = "settings.wallpaperBlurred"
        static let legacySolid = "settings.opaqueSurfaces"
        static let crop = "settings.wallpaperCrop"

        /// Resolve old design keys and the old shared opacity switch before reading either photo.
        @MainActor static func restore(in defaults: UserDefaults) -> (AppDesignStyle, Wallpaper) {
            let storedDesign = defaults.string(forKey: design)
            let style = storedDesign.flatMap(AppDesignStyle.init(stored:))?.available ?? .standard
            if storedDesign != nil, storedDesign != style.rawValue { defaults.set(style.rawValue, forKey: design) }
            let stored = defaults.string(forKey: wallpaper).flatMap(Wallpaper.init(rawValue:))
            let source = stored.flatMap { $0.suits(style) ? $0 : nil } ?? style.defaultWallpaper
            if defaults.string(forKey: wallpaper) != source.rawValue { defaults.set(source.rawValue, forKey: wallpaper) }
            if defaults.object(forKey: blurred) == nil, let previous = defaults.object(forKey: legacySolid) as? Bool {
                defaults.set(previous, forKey: blurred)
            }
            defaults.removeObject(forKey: legacySolid)
            return (style, source)
        }
    }
}

/// Settings scoped to a classic design. A chosen personal photo still spans designs.
struct DesignPreferences {
    let wallpaper: Wallpaper
    let adaptive: Bool
    let blurred: Bool

    private static func key(_ design: AppDesignStyle) -> String { "appearance.local." + design.rawValue }

    func save(_ design: AppDesignStyle, in defaults: UserDefaults) {
        let prefix = Self.key(design)
        if wallpaper != .photo { defaults.set(wallpaper.rawValue, forKey: prefix + ".wallpaper") }
        defaults.set(adaptive, forKey: prefix + ".adaptive")
        defaults.set(blurred, forKey: prefix + ".blurred")
    }

    static func removeAll(in defaults: UserDefaults) {
        for style in AppDesignStyle.allCases {
            for suffix in [".wallpaper", ".adaptive", ".blurred"] {
                defaults.removeObject(forKey: key(style) + suffix)
            }
        }
    }

    func resolve(_ design: AppDesignStyle, in defaults: UserDefaults) -> Self {
        let prefix = Self.key(design)
        let stored = defaults.string(forKey: prefix + ".wallpaper").flatMap(Wallpaper.init(rawValue:))
        let preset = stored.flatMap { $0 != .photo && $0.suits(design) ? $0 : nil } ?? design.defaultWallpaper
        return Self(wallpaper: wallpaper == .photo ? .photo : preset,
                    adaptive: defaults.object(forKey: prefix + ".adaptive") as? Bool ?? adaptive,
                    blurred: defaults.object(forKey: prefix + ".blurred") as? Bool ?? blurred)
    }
}
