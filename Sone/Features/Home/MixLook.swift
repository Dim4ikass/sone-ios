import Foundation

/// Cover art of the mixes in one design. Lengths are fractions of the cover's side.
struct MixLook {
    let top: RGB
    let bottom: RGB
    /// Behind the caption, the badge and the play symbol.
    let plate: RGB
    let plateOpacity: Double
    let ink: RGB
    /// The square window of the artist picture, centered horizontally.
    let photoSide: Double
    let photoTop: Double
    let photoRadius: Double
    let plateRadius: Double

    /// - Parameter place: 0 flow, 1 daily, 2 weekly, 3 releases, from 4 on the numbered mixes.
    static func of(_ design: AppDesignStyle, place: Int) -> MixLook {
        switch design {
        case .liquidGlass:
            return look(glass, place, plate: 0x12141C, 0.72, ink: 0xFFFFFF, photo: (1, 0, 0), corner: 0.095)
        case .scrapbook:
            return look(scrapbook, place, plate: 0xFBF4E7, 1, ink: 0x3A2A1C, photo: (0.68, 0.06, 0.02), corner: 0.02)
        case .blockworld:
            return look(blocks, place, plate: 0x30251F, 1, ink: 0xFFFFFF, photo: (0.82, 0.07, 0), corner: 0)
        case .silk, .aura:
            return look(silk, place, plate: 0x121524, 0.84, ink: 0xF6F0E4, photo: (0.68, 0.05, 0.34), corner: 0.05)
        case .neon, .swiss, .milk:
            return look(neon, place, plate: 0x050507, 0.92, ink: 0xFFFFFF, photo: (1, 0, 0), corner: 0.04)
        case .aero:
            return look(aero, place, plate: 0x034A78, 0.9, ink: 0xFFFFFF, photo: (0.7, 0.05, 0.14), corner: 0.095)
        }
    }

    /// Six colors in turn, the first numbered mix takes the first one.
    static func place(numbered number: Int) -> Int { 4 + (max(number, 1) - 1) % 6 }

    private static func look(
        _ colors: [(UInt32, UInt32)], _ place: Int, plate: UInt32, _ opacity: Double, ink: UInt32,
        photo: (side: Double, top: Double, radius: Double), corner: Double
    ) -> MixLook {
        let pair = colors[max(place, 0) % colors.count]
        return MixLook(top: RGB(pair.0), bottom: RGB(pair.1), plate: RGB(plate), plateOpacity: opacity, ink: RGB(ink),
                       photoSide: photo.side, photoTop: photo.top, photoRadius: photo.radius, plateRadius: corner)
    }

    // Order of every list: flow, daily, weekly, releases, then six numbered mixes.

    /// Clear jewel tones.
    private static let glass: [(UInt32, UInt32)] = [
        (0x6A7BFF, 0x1A1F4D), (0xFF9A6B, 0x7A2F4A), (0x5AD1DE, 0x124A66), (0xC58CFF, 0x3D2370),
        (0x7FD99A, 0x14503C), (0x6EA8FF, 0x1C2F73), (0xF28BC1, 0x5E1D4E), (0xFFC864, 0x77431A),
        (0x47D6BD, 0x0C4A4A), (0xFF7180, 0x6B1830)
    ]

    /// Colored cardstock.
    private static let scrapbook: [(UInt32, UInt32)] = [
        (0xD68A72, 0xA9573F), (0xE0B75A, 0xB07F2B), (0x82B09C, 0x4F7F6C), (0x8FA3CC, 0x58709C),
        (0xC98A58, 0x8F5A31), (0x93A878, 0x627A48), (0xC27A86, 0x8E4755), (0x7FA7AE, 0x4A7279),
        (0xA98BB0, 0x735A7C), (0xCF9C4C, 0x9A6A22)
    ]

    /// Grass, gold, diamond, amethyst, lava, lapis, emerald, redstone, stone and cherry.
    private static let blocks: [(UInt32, UInt32)] = [
        (0x93CF46, 0x387334), (0xF5C542, 0x9A6B12), (0x76E6EE, 0x1D7F8C), (0xB78AF0, 0x553093),
        (0xFF9244, 0x9C3412), (0x5D86E8, 0x1F3580), (0x49D876, 0x12703A), (0xF0524A, 0x7C1715),
        (0xB4B8BD, 0x5B6066), (0xFFABD7, 0xA44479)
    ]

    /// Satin in ice and gold.
    private static let silk: [(UInt32, UInt32)] = [
        (0xAEC9FF, 0x222A52), (0xF3CA81, 0x4A2F1C), (0x9ED8E6, 0x153B4D), (0xD7B7F4, 0x36234F),
        (0xB9D8B0, 0x1F3D33), (0xAFC2F7, 0x1D2858), (0xF0B4C6, 0x4D1F36), (0xE9C9A0, 0x49301F),
        (0xA6DCD0, 0x123F3D), (0xF2A7A0, 0x501F26)
    ]

    /// Tube light on black.
    private static let neon: [(UInt32, UInt32)] = [
        (0x00F0FF, 0x06151A), (0xFFB02E, 0x1A1106), (0x3DFF9A, 0x06180F), (0xB45CFF, 0x120A1C),
        (0xFF2E88, 0x1B0710), (0x4D7CFF, 0x080D1E), (0xD7FF2F, 0x131806), (0xFF425B, 0x1C080B),
        (0x00E5C0, 0x061815), (0xFF6A2B, 0x1C0D06)
    ]

    /// Sky, ocean, aqua and meadow only: no warm tones.
    private static let aero: [(UInt32, UInt32)] = [
        (0x7FE8FF, 0x0077C8), (0x8BE3FF, 0x1496E0), (0x4FF0D6, 0x007F9E), (0xB9F56A, 0x0A9A72),
        (0x66D9FF, 0x0561C4), (0x6CF2C2, 0x008A7A), (0xA8E84C, 0x188A3C), (0x5FC8FF, 0x2348B8),
        (0x45E6EA, 0x0A72A8), (0x8CF08A, 0x06808A)
    ]
}
