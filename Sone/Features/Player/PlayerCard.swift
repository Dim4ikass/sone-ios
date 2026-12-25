import SwiftUI

/// Draws the player for one step between the mini player and the whole screen.
///
/// The cover belongs to both players: an empty view on the card marks its place in every step, also below the finger, and
/// `matchedGeometryEffect` keeps the one cover that can be seen there. It lies above the card and never fades with it.
/// Two sources, one in each player, would leave nothing to follow for a finger that stops halfway.
struct PlayerCard<Content: View>: View, Animatable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    @Namespace private var morph

    private var progress: CGFloat
    private let size: CGSize
    private let mini: CGRect
    private let cover: CGRect
    private let coverScale: CGFloat
    private let isMounted: Bool
    private let isFlying: Bool
    private let track: Track?
    private let station: RadioStation?
    private let onFrame: (CGFloat) -> Void
    private let content: Content

    private static var coverID: String { "cover" }

    init(
        progress: CGFloat, size: CGSize, mini: CGRect, cover: CGRect, coverScale: CGFloat, isMounted: Bool, isFlying: Bool,
        track: Track?, station: RadioStation?, onFrame: @escaping (CGFloat) -> Void, @ViewBuilder content: () -> Content
    ) {
        self.progress = progress
        self.size = size
        self.mini = mini
        self.cover = cover
        self.coverScale = coverScale
        self.isMounted = isMounted
        self.isFlying = isFlying
        self.track = track
        self.station = station
        self.onFrame = onFrame
        self.content = content()
    }

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let _ = onFrame(progress)
        let screen = CGRect(origin: .zero, size: size)
        let card = reduceMotion ? screen : mini.blended(to: screen, place)
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.4 * place).allowsHitTesting(false)

            ZStack(alignment: .topLeading) {
                // It moves by itself, which would cost power behind a closed player.
                if isMounted {
                    PlayerBackdrop()
                        .frame(width: size.width, height: size.height)
                        .transition(.identity)
                }
                content
                    .frame(width: size.width, height: size.height)
                    .coordinateSpace(.named(PlayerScreen.space))
                    .opacity(part(from: 0.3, to: 0.75))
                    .offset(y: card.minY)
                if !reduceMotion { coverPlace(above: card.minY) }
            }
            .clipShape(CardShape(card: card, radius: radius))
            // At the very end the mini player below takes over.
            .opacity(reduceMotion ? place : part(from: 0, to: 0.2))

            if !reduceMotion { flyingCover }
        }
        .frame(width: size.width, height: size.height)
    }

    /// The springs run a little past their end. No radius below zero and no card wider than the screen may come out of it.
    private var place: CGFloat { min(1, max(0, progress)) }

    /// The only source of the geometry that the flying cover takes over.
    private func coverPlace(above top: CGFloat) -> some View {
        let small = MiniPlayer.coverFrame(in: mini)
        let large = (cover.width > 0 ? cover : fallbackCover).scaled(by: coverScale).offsetBy(dx: 0, dy: top)
        let frame = small.blended(to: large, place)
        return Color.clear
            .matchedGeometryEffect(id: Self.coverID, in: morph)
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)
            .allowsHitTesting(false)
    }

    private var flyingCover: some View {
        let radius = MiniPlayer.coverRadius.blended(to: Metrics.panelRadius * coverScale, place)
        return Group {
            if let station {
                StationLogo(station: station, cornerRadius: radius)
            } else {
                CoverView(track: track, cornerRadius: radius)
            }
        }
            .matchedGeometryEffect(id: Self.coverID, in: morph, isSource: false)
            .shadow(color: PlayerScreen.coverShadow(isDark: colorScheme == .dark, part: place), radius: 18, y: 10)
            .opacity(isFlying ? 1 : 0)
            .allowsHitTesting(false)
    }

    /// For the one frame before the player has its layout.
    private var fallbackCover: CGRect {
        let side = min(size.width - 48, 512)
        return CGRect(x: (size.width - side) / 2, y: 120, width: side, height: side)
    }

    /// The corners of the display at the top, those of the mini player at the end. Square when it fills the screen.
    private var radius: CGFloat {
        (Metrics.panelRadius + 26 * place) * min(1, (1 - place) * 20)
    }

    private func part(from start: CGFloat, to end: CGFloat) -> CGFloat {
        min(1, max(0, (progress - start) / (end - start)))
    }
}

private struct CardShape: Shape {
    let card: CGRect
    let radius: CGFloat

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRoundedRect(in: card, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
        return path
    }
}

private extension CGFloat {
    func blended(to other: CGFloat, _ part: CGFloat) -> CGFloat { self + (other - self) * part }
}

private extension CGRect {
    func blended(to other: CGRect, _ part: CGFloat) -> CGRect {
        CGRect(
            x: minX.blended(to: other.minX, part), y: minY.blended(to: other.minY, part),
            width: max(0, width.blended(to: other.width, part)), height: max(0, height.blended(to: other.height, part))
        )
    }

    func scaled(by factor: CGFloat) -> CGRect {
        insetBy(dx: width * (1 - factor) / 2, dy: height * (1 - factor) / 2)
    }
}
