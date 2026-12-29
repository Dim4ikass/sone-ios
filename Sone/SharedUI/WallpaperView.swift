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
                if phase == .active && active && !paused && !reduced && !ProcessInfo.processInfo.isLowPowerModeEnabled {
                    TimelineView(.animation(minimumInterval: 1.0 / 15)) { tick in
                        WallpaperMotion(wallpaper: wallpaper, time: tick.date.timeIntervalSinceReferenceDate)
                    }
                } else if wallpaper != .aeroLive {
                    WallpaperMotion(wallpaper: wallpaper)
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

    init(wallpaper: Wallpaper, time: Double = 4.2) {
        self.wallpaper = wallpaper
        self.time = time
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            if wallpaper == .glassLive || wallpaper == .silkLive {
                sheen(size)
            } else {
                let count = wallpaper == .voxelLive ? 25 : (wallpaper == .scrapbookLive ? 10 : 8)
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
        let angle = time * .pi / 12
        let mist = wallpaper == .glassLive
        let diameter = max(size.width, size.height) * 0.94
        ForEach(0..<3, id: \.self) { i in
            let wave = CGFloat(sin(angle + Double(i) * 2))
            let glow = mist ? (scheme == .dark ? RGB(0xB8CBDF).color : .white) : RGB(0xFFDE9C).color
            RadialGradient(colors: [glow.opacity(mist ? 0.18 : 0.24), .clear],
                           center: .center, startRadius: 0, endRadius: diameter / 2)
                .frame(width: diameter, height: diameter)
                .scaleEffect(x: mist ? 1 : 0.48, y: mist ? 0.54 : 1)
                .rotationEffect(.degrees(mist ? -12 : 32))
                .position(x: size.width * (0.50 + wave * 0.55), y: size.height * (0.21 + CGFloat(i) * 0.29))
        }
    }

    @ViewBuilder private func particle(_ i: Int, size: CGSize) -> some View {
        let seed = Double(i)
        let phase = time / 24
        let classic = wallpaper == .aeroLive || wallpaper == .voxelLive
        let cycle = classic ? time / (18 + Double(i % 4) * 5) + seed * 0.382 : phase * Double(1 + i % 2) + seed * 0.38197
        let p = cycle.truncatingRemainder(dividingBy: 1)
        let sway = sin((classic ? time * 0.49 : phase * 4 * .pi) + seed * 3)
        let lane = classic ? 0.08 + Double(i * 37 % 97) / 115 : (seed * 0.618 + 0.12).truncatingRemainder(dividingBy: 1)
        let x = size.width * CGFloat(lane + sway * 0.055)
        let y = size.height * CGFloat(classic ? p : 1.24 * p - 0.12)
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
        case .scrapbookLive:
            let side = CGFloat(13 + i * 7 % 11) * unit
            LeafShape()
                .fill(LinearGradient(colors: [RGB(0xA6DC58).color, RGB(0x318647).color],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: side, height: side * 0.62)
                .scaleEffect(x: 1, y: 0.8 + CGFloat(sway) * 0.2)
                .rotationEffect(.degrees(seed * 83 + 52 * sway))
                .opacity(0.82 * fade).position(x: x, y: y)
        case .voxelLive:
            let side = CGFloat(2 + i % 4) * unit
            Rectangle().fill(Color.white).frame(width: side, height: side)
                .opacity(0.65 * fade).position(x: x.rounded(), y: y.rounded())
        case .neonLive:
            let travel = (phase + seed / 8).truncatingRemainder(dividingBy: 1) * 10
            if travel < 1 {
                Capsule().fill(LinearGradient(colors: [.clear, RGB(0x81B1FF).color, .white],
                                              startPoint: .leading, endPoint: .trailing))
                    .frame(width: 88 * unit, height: 2).rotationEffect(.degrees(148))
                    .opacity(0.72 * sin(travel * .pi))
                    .position(x: size.width * CGFloat(0.9 - travel * 0.8),
                              y: size.height * CGFloat(lane * 0.72) + size.width * CGFloat(0.5 * travel))
            }
        default: EmptyView()
        }
    }
}

private struct LeafShape: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: x * rect.width, y: y * rect.height)
        }
        var shape = Path()
        shape.move(to: p(0, 0.1))
        shape.addCurve(to: p(1, 0.87), control1: p(0.58, -0.06), control2: p(0.75, 0.14))
        shape.addLine(to: p(0.27, 0.28))
        shape.addLine(to: p(0.96, 0.91))
        shape.addCurve(to: p(0, 0.1), control1: p(0.37, 1.08), control2: p(0.09, 0.76))
        shape.closeSubpath()
        return shape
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
