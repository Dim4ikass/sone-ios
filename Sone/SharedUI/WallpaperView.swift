import SwiftUI

/// The same contrast treatment also applies to the wallpaper copies behind the floating bars.
struct WallpaperView: View {
    @EnvironmentObject private var appearance: AppearanceStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isActiveTab) private var active

    @Environment(\.visualsPaused) private var paused
    var showsMotion = true
    var allowsVideo = false

    var body: some View {
        Crossfade(appearance.look, animation: { $0.isOfDesign ? nil : Motion.backdrop }) { look in
            WallpaperContentView(content: look.content, crop: appearance.crop)
        }
        // Only the artwork goes through this pass. Overlaid controls and subsequent
        // material layers keep the same contrast and opacity in either mode.
        .blur(radius: appearance.wallpaperBlurred ? 16 : 0, opaque: true)
        .clipped()
        .overlay {
            if appearance.resolvedWallpaper == .photo {
                (scheme == .dark ? Color.black : Color.white).opacity(scheme == .dark ? 0.52 : 0.57)
            } else if appearance.resolvedWallpaper.design == .blockworld {
                let dark = appearance.resolvedWallpaper == .blockCave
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
            if wallpaper.isAnimated {
                let canMove = showsMotion && phase == .active && active && !paused && !reduced
                    && !ProcessInfo.processInfo.isLowPowerModeEnabled
                WallpaperAnimation(wallpaper: wallpaper, enabled: canMove, allowsVideo: allowsVideo)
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
            let count = wallpaper == .voxelLive ? 25 : 8
            ForEach(0..<count, id: \.self) { i in
                particle(i, size: size)
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func particle(_ i: Int, size: CGSize) -> some View {
        let seed = Double(i)
        let p = (time / (18 + Double(i % 4) * 5) + seed * 0.382).truncatingRemainder(dividingBy: 1)
        let sway = sin(time * 0.49 + seed * 3)
        let lane = wallpaper == .aeroLive ? 0.92 - seed * 0.12 : 0.08 + Double(i * 37 % 97) / 115
        let x = size.width * CGFloat(lane + sway * 0.055)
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
        case .voxelLive:
            let side = CGFloat(2 + i % 4) * unit
            Rectangle().fill(Color.white).frame(width: side, height: side)
                .opacity(0.65 * fade).position(x: x.rounded(), y: y.rounded())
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
