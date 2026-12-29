import AVFoundation
#if os(iOS)
import CoreImage
#endif
import SwiftUI
import UIKit

extension Wallpaper {
    /// Match the exact opacity of the Android poster and video layers.
    func loopVeil(dark: Bool, accent: RGB? = nil) -> Color {
        func color(_ rgb: UInt32) -> Color {
            let base = RGB(rgb)
            return (accent.map { base.mixed(with: $0, amount: dark ? 0.26 : 0.19) } ?? base).color
        }
        if !dark {
            switch self {
            case .loopSilk: return color(0xD6E4FF).opacity(0.77)
            case .loopAurora: return color(0xC4EDFF).opacity(0.74)
            case .loopSakura: return color(0xFFE2EB).opacity(0.72)
            case .loopKoi: return color(0xE2FFE7).opacity(0.64)
            default: return .clear
            }
        }
        switch self {
        case .loopKoi: return color(0x000000).opacity(0.54)
        case .loopAurora: return color(0x000000).opacity(0.50)
        case .loopSakura: return color(0x000000).opacity(0.32)
        case .loopSilk: return color(0x000000).opacity(0.51)
        default: return color(0x000000).opacity(0.12)
        }
    }
}

/// Wallpaper movement is independent of audio playback. Only the visible catalog
/// can create a video layer. Backdrop copies and preview grids always use the poster.
struct WallpaperAnimation: View {
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var appearance: AppearanceStore
    @Environment(\.colorScheme) private var scheme

    let wallpaper: Wallpaper
    let enabled: Bool
    let allowsVideo: Bool

    var body: some View {
        let accent = appearance.isAdaptive ? theme.cover?.accent : nil
        if let name = wallpaper.loopAsset {
            ZStack {
                if allowsVideo && enabled {
                    WallpaperVideo(name: name, blurred: appearance.wallpaperBlurred)
                        .id(name).id(appearance.wallpaperBlurred)
                }
                wallpaper.loopVeil(dark: scheme == .dark, accent: accent)
                    .animation(Motion.backdrop, value: accent)
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        } else if enabled {
            TimelineView(.animation(minimumInterval: 1.0 / 15)) { tick in
                WallpaperMotion(wallpaper: wallpaper, time: tick.date.timeIntervalSinceReferenceDate)
                    .blur(radius: appearance.wallpaperBlurred ? 16 : 0)
            }
        } else if wallpaper != .aeroLive {
            WallpaperMotion(wallpaper: wallpaper)
                .blur(radius: appearance.wallpaperBlurred ? 16 : 0)
        }
    }
}

private struct WallpaperVideo: View {
    let name: String
    let blurred: Bool
    @State private var movie: AVPlayerItem?

    var body: some View {
        Color.clear.overlay {
            if let movie {
                VideoLayer(movie: movie)
                    .transition(.opacity)
            }
        }
        .task(id: name) {
            do {
                // Leave the matching poster on screen during navigation and rapid switches.
                try await Task.sleep(for: .milliseconds(320))
                guard let url = Bundle.main.url(forResource: name, withExtension: "mp4") else { return }
                let asset = AVURLAsset(url: url)
                let duration = try await asset.load(.duration)
                guard duration.seconds.isFinite, duration.seconds > 0 else { return }
                let item = AVPlayerItem(asset: asset)
                // AVPlayerLayer is not part of SwiftUI's raster layer. Filter actual
                // video frames on the GPU, keeping the blurred poster until ready.
                if blurred {
                    item.videoComposition = try await AVVideoComposition.videoComposition(
                        with: asset, applyingCIFiltersWithHandler: { request in
                            let input = request.sourceImage
                            let sigma = Double(min(input.extent.width, input.extent.height)) * 0.04
                            let output = input.clampedToExtent().applyingGaussianBlur(sigma: sigma)
                            request.finish(with: output.cropped(to: input.extent), context: nil)
                        }
                    )
                }
                try Task.checkCancellation()
                withAnimation(.easeOut(duration: 0.14)) { movie = item }
            } catch {
                // A cancelled or unavailable movie leaves the static artwork in place.
            }
        }
    }
}

private struct VideoLayer: UIViewRepresentable {
    let movie: AVPlayerItem

    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        private let video = AVQueuePlayer(items: [])
        private var repeating: AVPlayerLooper?

        func start(_ movie: AVPlayerItem) {
            guard let display = layer as? AVPlayerLayer else { return }
            isUserInteractionEnabled = false
            video.isMuted = true
            video.allowsExternalPlayback = false
            display.videoGravity = .resizeAspectFill
            display.player = video
            repeating = AVPlayerLooper(player: video, templateItem: movie)
            video.play()
        }

        func stop() {
            video.pause()
            (layer as? AVPlayerLayer)?.player = nil
            repeating?.disableLooping()
            repeating = nil
            video.removeAllItems()
        }
    }

    func makeUIView(context: Context) -> Surface {
        let view = Surface(frame: .zero)
        view.start(movie)
        return view
    }

    func updateUIView(_ uiView: Surface, context: Context) {}

    static func dismantleUIView(_ uiView: Surface, coordinator: ()) {
        uiView.stop()
    }
}
