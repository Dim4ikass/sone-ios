import SwiftUI

/// Where the mini player lies on the screen. The player grows out of there and goes back in.
@MainActor
final class PlayerDock: ObservableObject {
    /// Above the tab bar.
    @Published var tabFrame = CGRect.zero
    /// On the screens that were opened from the menu of the profile.
    @Published var menuFrame = CGRect.zero
}

/// The full-screen player above everything else. A pull down moves it together with the finger, all the way into the
/// mini player, and at any moment back again.
struct PlayerLayer: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var dock: PlayerDock

    /// 0 is the mini player, 1 the whole screen.
    @State private var progress: CGFloat = 0
    /// Where the running animation ends.
    @State private var target: CGFloat = 0
    @State private var isMounted = false
    /// While it moves, one cover flies between both players and theirs are hidden.
    @State private var isMoving = false
    @State private var generation = 0
    /// Progress at the moment in which the finger took the player.
    @State private var grabbed: CGFloat?
    @State private var live = LiveValue()
    @State private var cover = CGRect.zero

    init(dock: PlayerDock) {
        self.dock = dock
    }

    var body: some View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            let size = CGSize(
                width: geometry.size.width + insets.leading + insets.trailing,
                height: geometry.size.height + insets.top + insets.bottom
            )
            let mini = miniFrame(in: size)
            PlayerCard(
                progress: progress,
                size: size,
                mini: mini,
                cover: cover,
                coverScale: (radio.station == nil ? audio.isActive : radio.isActive) ? 1 : PlayerScreen.pausedScale,
                isMounted: isMounted,
                isMoving: isMoving,
                track: audio.currentTrack,
                station: radio.station,
                onFrame: { [live] in live.value = $0 }
            ) {
                if isMounted {
                    if let station = radio.station {
                        RadioPlayerScreen(station: station, insets: insets, isCoverHidden: isMoving) { cover = $0 }
                            .transition(.identity)
                    } else {
                        PlayerScreen(insets: insets, isCoverHidden: isMoving) { cover = $0 }
                            .transition(.identity)
                    }
                }
            }
            .ignoresSafeArea()
            .gesture(DirectionalPan(
                axis: .vertical,
                isExclusive: true,
                canBegin: { value, view in
                    isMounted && value.velocity.y > 0 && view?.isScrolledToTop != false
                },
                onChange: { drag($0, height: mini.minY) },
                onEnd: { release($0, height: mini.minY) }
            ))
        }
        .allowsHitTesting(isMounted)
        .accessibilityHidden(!router.isPlayerPresented)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { router.isPlayerPresented = false }
        .onChange(of: router.isPlayerPresented) { _, isPresented in
            let newTarget: CGFloat = isPresented ? 1 : 0
            if newTarget != target { settle(at: newTarget, Motion.smooth) }
        }
    }

    /// Before the first layout it is a guess, and nobody will see it.
    private func miniFrame(in size: CGSize) -> CGRect {
        let frame = router.menuRoot == nil ? dock.tabFrame : dock.menuFrame
        guard frame.width > 0 else {
            return CGRect(x: Metrics.gap, y: size.height - 160, width: size.width - 2 * Metrics.gap, height: 60)
        }
        return frame
    }

    // MARK: - Movement

    private func drag(_ value: PanValue, height: CGFloat) {
        let start = grabbed ?? live.value
        if grabbed == nil {
            grabbed = start
            generation += 1
            isMoving = true
        }
        // The upper edge of the player stays at the finger.
        progress = min(1, max(0, start - value.translation.y / max(1, height)))
    }

    private func release(_ value: PanValue?, height: CGFloat) {
        guard grabbed != nil else { return }
        grabbed = nil
        let velocity = value?.velocity.y ?? 0
        let pulled = (1 - progress) * height
        let isClosed = value != nil && Motion.projected(pulled, velocity: velocity) > height * 0.35
        settle(
            at: isClosed ? 0 : 1,
            Motion.release(velocity: velocity, distance: isClosed ? height - pulled : -pulled)
        )
    }

    private func settle(at newTarget: CGFloat, _ animation: Animation) {
        generation += 1
        let current = generation
        target = newTarget
        isMounted = true
        isMoving = true
        if newTarget == 1 { UIApplication.shared.endEditing() }
        withAnimation(animation) {
            progress = newTarget
        } completion: {
            guard generation == current else { return }
            isMoving = false
            if newTarget == 0 { isMounted = false }
        }
        if router.isPlayerPresented != (newTarget == 1) { router.isPlayerPresented = newTarget == 1 }
    }
}

/// Draws the player for one step between the mini player and the whole screen.
private struct PlayerCard<Content: View>: View, Animatable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var progress: CGFloat
    private let size: CGSize
    private let mini: CGRect
    private let cover: CGRect
    private let coverScale: CGFloat
    private let isMounted: Bool
    private let isMoving: Bool
    private let track: Track?
    private let station: RadioStation?
    private let onFrame: (CGFloat) -> Void
    private let content: Content

    init(
        progress: CGFloat, size: CGSize, mini: CGRect, cover: CGRect, coverScale: CGFloat, isMounted: Bool, isMoving: Bool,
        track: Track?, station: RadioStation?, onFrame: @escaping (CGFloat) -> Void, @ViewBuilder content: () -> Content
    ) {
        self.progress = progress
        self.size = size
        self.mini = mini
        self.cover = cover
        self.coverScale = coverScale
        self.isMounted = isMounted
        self.isMoving = isMoving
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
        let card = reduceMotion ? CGRect(origin: .zero, size: size) : mini.blended(to: CGRect(origin: .zero, size: size), progress)
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.4 * progress).allowsHitTesting(false)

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
                if !reduceMotion { flyingCover(above: card.minY) }
            }
            .clipShape(CardShape(card: card, radius: radius))
            // At the very end the mini player below takes over.
            .opacity(reduceMotion ? progress : part(from: 0, to: 0.2))
        }
        .frame(width: size.width, height: size.height)
    }

    private func flyingCover(above top: CGFloat) -> some View {
        let small = MiniPlayer.coverFrame(in: mini)
        let large = (cover.width > 0 ? cover : fallbackCover).scaled(by: coverScale).offsetBy(dx: 0, dy: top)
        let frame = small.blended(to: large, progress)
        let radius = MiniPlayer.coverRadius.blended(to: Metrics.panelRadius * coverScale, progress)
        return Group {
            if let station {
                StationLogo(station: station, cornerRadius: radius)
            } else {
                CoverView(track: track, cornerRadius: radius)
            }
        }
            .frame(width: frame.width, height: frame.height)
            .shadow(color: PlayerScreen.coverShadow(isDark: colorScheme == .dark, part: progress), radius: 18, y: 10)
            .offset(x: frame.minX, y: frame.minY)
            .opacity(isMoving ? 1 : 0)
            .allowsHitTesting(false)
    }

    /// For the one frame before the player has its layout.
    private var fallbackCover: CGRect {
        let side = min(size.width - 48, 512)
        return CGRect(x: (size.width - side) / 2, y: 120, width: side, height: side)
    }

    /// The corners of the display at the top, those of the mini player at the end. Square when it fills the screen.
    private var radius: CGFloat {
        (Metrics.panelRadius + 26 * progress) * min(1, (1 - progress) * 20)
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
