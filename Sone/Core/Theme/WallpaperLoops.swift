import Foundation

extension Wallpaper {
    /// Names match Android. The JPEG is the first frame of the matching local, silent MP4.
    var loopAsset: String? {
        switch self {
        case .loopSilk: return "loop-silk"
        case .loopAurora: return "loop-aurora"
        case .loopSakura: return "loop-sakura"
        case .loopKoi: return "loop-koi"
        default: return nil
        }
    }

    var loopAccent: RGB? {
        switch self {
        case .loopSilk: return RGB(0xB7B8CF)
        case .loopAurora: return RGB(0x55C6C1)
        case .loopSakura: return RGB(0xE092AB)
        case .loopKoi: return RGB(0xE09564)
        default: return nil
        }
    }
}
