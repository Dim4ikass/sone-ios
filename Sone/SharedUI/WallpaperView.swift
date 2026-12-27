import SwiftUI

/// The same contrast treatment also applies to the wallpaper copies behind the floating bars.
struct WallpaperView: View {
    @EnvironmentObject private var appearance: AppearanceStore
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isActiveTab) private var active

    @Environment(\.visualsPaused) private var paused
    var showsMotion = true

    var body: some View {
        Crossfade(appearance.look, animation: { $0.isOfDesign ? Motion.design : Motion.backdrop }) { look in
            WallpaperContentView(content: look.content, crop: appearance.crop)
        }
        .overlay {
            if appearance.resolvedWallpaper.design == .blockworld {
                let dark = appearance.resolvedWallpaper == .blockCave || appearance.resolvedWallpaper == .blockLava
                LinearGradient(
                    colors: [
                        Color.black.opacity(dark ? 0.30 : 0.46),
                        Color.black.opacity(dark ? 0.18 : 0.28),
                        Color.black.opacity(dark ? 0.40 : 0.54)
                    ],
                    startPoint: .top, endPoint: .bottom
                )
            }
        }
        .overlay {
            let wallpaper = appearance.resolvedWallpaper
            if showsMotion && wallpaper.liveBase != nil {
                // Resolve the season outside the timeline. Only the decorative overlay needs redraws.
                let snow = WallpaperMotion.snowy(wallpaper)
                if phase == .active && active && !paused && !reduced && !ProcessInfo.processInfo.isLowPowerModeEnabled {
                    TimelineView(.animation(minimumInterval: 1.0 / 15)) { tick in
                        WallpaperMotion(wallpaper: wallpaper, time: tick.date.timeIntervalSinceReferenceDate, snow: snow)
                    }
                } else if wallpaper != .aeroLive {
                    WallpaperMotion(wallpaper: wallpaper, snow: snow)
                }
            }
        }
    }
}

/// Decorative layer only. The underlying photo or painted scene never depends on the clock.
struct WallpaperMotion: View {
    @Environment(\.colorScheme) private var scheme
    let wallpaper: Wallpaper
    let time: Double
    let snow: Bool

    init(wallpaper: Wallpaper, time: Double = 4.2, snow: Bool? = nil) {
        self.wallpaper = wallpaper
        self.time = time
        self.snow = snow ?? Self.snowy(wallpaper)
    }

    static func snowy(_ wallpaper: Wallpaper, at date: Date = Date()) -> Bool {
        guard wallpaper == .scrapbookLive else { return false }
        let month = Calendar(identifier: .gregorian).component(.month, from: date)
        return month == 12 || month == 1 || month == 2
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            if wallpaper == .glassLive || wallpaper == .silkLive {
                sheen(size)
            } else {
                let count = wallpaper == .voxelLive ? 25 : (snow ? 18 : 8)
                ForEach(0..<count, id: \.self) { i in
                    particle(i, size: size)
                }
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func sheen(_ size: CGSize) -> some View {
        // Two lights out of phase keep one moving while the other turns around.
        let wave = CGFloat(sin(time * 0.42))
        let drift = CGFloat(cos(time * 0.42))
        let dark = scheme == .dark
        if wallpaper == .glassLive {
            let diameter = min(max(size.width, size.height), min(size.width, size.height) * 1.3)
            glow(diameter: diameter, color: RGB(dark ? 0x37FFDC : 0x0399C8).color)
                .position(x: size.width * (0.50 + 0.40 * wave), y: size.height * (0.32 + 0.19 * drift))
            glow(diameter: diameter * 0.9, color: RGB(dark ? 0xB588FF : 0x8553ED).color)
                .position(x: size.width * (0.50 - 0.45 * drift), y: size.height * (0.65 + 0.20 * wave))
        } else {
            let highlight = dark ? RGB(0xE2ECFF).color : Color.white
            let shadow = RGB(0x26366A).color
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: shadow.opacity(0.22), location: 0.19),
                .init(color: highlight.opacity(0.35), location: 0.36),
                .init(color: .clear, location: 0.58),
                .init(color: shadow.opacity(0.15), location: 0.69),
                .init(color: highlight.opacity(0.22), location: 0.81),
                .init(color: .clear, location: 1)
            ], startPoint: .leading, endPoint: .trailing)
            .frame(width: size.width * 1.15, height: size.height + size.width * 0.8)
            .rotationEffect(.degrees(-25 + 8 * Double(drift)))
            .position(x: size.width * (0.5 + 0.35 * wave), y: size.height * 0.5)
        }
    }

    private func glow(diameter: CGFloat, color: Color) -> some View {
        RadialGradient(colors: [color.opacity(0.41), color.opacity(0.20), .clear],
                       center: .center, startRadius: 0, endRadius: diameter / 2)
            .frame(width: diameter, height: diameter)
    }

    @ViewBuilder private func particle(_ i: Int, size: CGSize) -> some View {
        let seed = Double(i)
        let p = (time / (18 + Double(i % 4) * 5) + seed * 0.382).truncatingRemainder(dividingBy: 1)
        let sway = sin(time * 0.49 + seed * 3)
        let x = size.width * CGFloat(0.08 + Double(i * 37 % 97) / 115 + sway * 0.055)
        let y = size.height * CGFloat(p)
        let unit = min(1, size.width / 320)
        let fade = min(1, sin(p * .pi) * 4)
        switch wallpaper {
        case .aeroLive:
            let d = CGFloat(24 + i * 19 % 58) * unit
            Circle()
                .strokeBorder(LinearGradient(colors: [.white, RGB(0x87E5FF).color.opacity(0.2), .white],
                                             startPoint: UnitPoint(x: 0, y: 0), endPoint: UnitPoint(x: 1, y: 1)), lineWidth: 1.6)
                .background {
                    Circle().fill(RadialGradient(colors: [.clear, Color.white.opacity(0.05), RGB(0x8CF3FF).color.opacity(0.4)],
                                                 center: .center, startRadius: 0, endRadius: d / 2))
                }
                .overlay {
                    Capsule().fill(Color.white).frame(width: d * 0.24, height: d * 0.08)
                        .rotationEffect(.degrees(-32)).offset(x: -d * 0.2, y: -d * 0.32)
                }
                .frame(width: d, height: d).opacity(0.63 * fade)
                .position(x: x, y: size.height - y)
        case .scrapbookLive where snow:
            let d = CGFloat(3 + i % 5) * unit
            Circle().fill(Color.white)
                .overlay { Circle().strokeBorder(RGB(0x8394B4).color.opacity(0.38), lineWidth: 0.7 * unit) }
                .frame(width: d, height: d)
                .opacity((0.55 + Double(i % 3) * 0.15) * fade)
                .position(x: x, y: y)
        case .scrapbookLive:
            Image(systemName: "leaf.fill").font(.system(size: CGFloat(15 + i % 4 * 3) * unit))
                .foregroundStyle(RGB(i.isMultiple(of: 2) ? 0xCA7132 : 0x8D9A54).color)
                .rotationEffect(.degrees(55 * sway + seed * 45))
                .opacity(0.51 * fade).position(x: x, y: y)
        case .voxelLive:
            let side = CGFloat(2 + i % 4) * unit
            Rectangle().fill(Color.white).frame(width: side, height: side)
                .opacity(0.65 * fade).position(x: x.rounded(), y: y.rounded())
        case .neonLive:
            let travel = (time / 24 + seed / 8).truncatingRemainder(dividingBy: 1) * 10
            if travel < 1 {
                Capsule().fill(LinearGradient(colors: [.clear, RGB(0x81B1FF).color, .white],
                                              startPoint: .leading, endPoint: .trailing))
                    .frame(width: 88 * unit, height: 2).rotationEffect(.degrees(29))
                    .opacity(0.63 * sin(travel * .pi))
                    .position(x: size.width * CGFloat(travel), y: y * 0.6 + size.width * CGFloat(0.55 * travel))
            }
        default: EmptyView()
        }
    }
}

private struct WallpaperContentView: View {
    let content: WallpaperLook.Content
    let crop: WallpaperCrop

    var body: some View {
        switch content {
        case .picture(let image): CroppedPhoto(image: image, crop: WallpaperCrop())
        case .photo(let image): CroppedPhoto(image: image, crop: crop)
        case .scene(let scene): WallpaperSceneView(scene: scene)
        case .color(let color): color.color
        }
    }
}

/// Fills its frame with the chosen part of a picture.
struct CroppedPhoto: View {
    let image: UIImage
    let crop: WallpaperCrop

    var body: some View {
        GeometryReader { geometry in
            let frame = crop.frame(of: image.size, in: geometry.size)
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
        }
        .clipped()
    }
}
