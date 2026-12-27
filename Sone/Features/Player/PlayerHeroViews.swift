import SwiftUI

extension View {
    /// The cover in the mini player, where the flight begins and ends.
    func playerHeroSource(isCovered: Bool) -> some View {
        modifier(PlayerHeroSource(isCovered: isCovered))
    }

    /// The large cover of the full-screen player. `scale` is the `scaleEffect` that was applied to it before.
    func playerHeroArtwork(scale: CGFloat) -> some View {
        modifier(PlayerHeroArtwork(scale: scale))
    }
}

private struct PlayerHeroSource: ViewModifier {
    @ObservedObject private var hero = PlayerHero.shared
    @State private var id = UUID()
    @State private var frame = CGRect.zero

    private let isCovered: Bool

    init(isCovered: Bool) {
        self.isCovered = isCovered
    }

    func body(content: Content) -> some View {
        let isFlying = hero.route != nil
        content
            .opacity(isFlying ? 0 : 1)
            .animation(nil, value: isFlying)
            .onGeometryChange(for: CGRect.self) { geometry in
                geometry.frame(in: .global)
            } action: { newFrame in
                frame = newFrame
                report(newFrame)
            }
            .onAppear { report(frame) }
            .onChange(of: isCovered) { _, _ in report(frame) }
            .onDisappear { hero.removeSource(id) }
    }

    /// A mini player below another layer is no place to fly to.
    private func report(_ frame: CGRect) {
        if isCovered || frame.width <= 0 {
            hero.removeSource(id)
        } else {
            hero.setSource(frame, id: id)
        }
    }
}

private struct PlayerHeroArtwork: ViewModifier {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var sheet: PlayerSheet
    @ObservedObject private var hero = PlayerHero.shared
    @State private var frame = CGRect.zero

    private let scale: CGFloat

    init(scale: CGFloat) {
        self.scale = scale
    }

    func body(content: Content) -> some View {
        let isFlying = hero.route != nil
        let isArriving = isFlying && hero.isArriving
        content
            .opacity(isArriving ? 0 : 1)
            // It is there at once below the flying cover, which then fades out. Two half covers would flash.
            .animation(nil, value: isArriving)
            .modifier(HeroVeil(closure: sheet.closure, isActive: isFlying))
            .onGeometryChange(for: CGRect.self) { geometry in
                geometry.frame(in: .named("Sone.PlayerSurface"))
            } action: { newFrame in
                frame = newFrame
                report(newFrame, scale: scale)
            }
            .onChange(of: scale) { _, newScale in report(frame, scale: newScale) }
            .onChange(of: design) { _, _ in report(frame, scale: scale) }
    }

    private func report(_ frame: CGRect, scale: CGFloat) {
        let side = frame.width * scale
        let visible = CGRect(x: frame.midX - side / 2, y: frame.midY - side / 2, width: side, height: side)
        hero.setArtwork(visible, radius: radius(side: side))
    }

    /// Outline of the cover in each design, see `PlayerArtwork`.
    private func radius(side: CGFloat) -> CGFloat {
        switch design {
        case .silk: return side / 2
        case .aero: return 28
        case .milk, .blockworld: return 0
        case .neon: return 27
        default: return Metrics.panelRadius
        }
    }
}

/// Hides the cover of the player while the flying one is away from it. Follows the sheet also within an animation.
private struct HeroVeil: ViewModifier, Animatable {
    private var closure: CGFloat
    private let isActive: Bool

    init(closure: CGFloat, isActive: Bool) {
        self.closure = closure
        self.isActive = isActive
    }

    var animatableData: CGFloat {
        get { closure }
        set { closure = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(isActive && closure > PlayerHeroPath.handoff ? 0 : 1)
    }
}

/// The only cover that moves. It lies above the sheet and is gone as soon as one of the real covers can be seen.
struct PlayerHeroFlight: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var sheet: PlayerSheet
    @ObservedObject private var hero = PlayerHero.shared

    init(sheet: PlayerSheet) {
        self.sheet = sheet
    }

    var body: some View {
        // Always there, so that the cover inside takes part in the animation from its first frame.
        Color.clear
            .modifier(HeroPlace(
                closure: sheet.closure,
                route: hero.route,
                isArriving: hero.isArriving,
                track: audio.currentTrack,
                shadow: PlayerScreen.coverShadow(isDark: colorScheme == .dark)
            ))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .ignoresSafeArea()
    }
}

private struct HeroPlace: ViewModifier, Animatable {
    private var closure: CGFloat
    private let route: PlayerHero.Route?
    private let isArriving: Bool
    private let track: Track?
    private let shadow: Color

    init(closure: CGFloat, route: PlayerHero.Route?, isArriving: Bool, track: Track?, shadow: Color) {
        self.closure = closure
        self.route = route
        self.isArriving = isArriving
        self.track = track
        self.shadow = shadow
    }

    var animatableData: CGFloat {
        get { closure }
        set { closure = newValue }
    }

    func body(content: Content) -> some View {
        content.overlay(alignment: .topLeading) {
            if let route {
                GeometryReader { geometry in
                    let origin = geometry.frame(in: .global).origin
                    let frame = PlayerHeroPath.frame(
                        from: route.source.offsetBy(dx: -origin.x, dy: -origin.y), to: route.target.frame, closure: closure, travel: route.travel
                    )
                    let radius = PlayerHeroPath.radius(
                        from: MiniPlayer.coverRadius, to: route.target.radius, closure: closure
                    )
                    CoverView(track: track, cornerRadius: min(radius, frame.width / 2))
                        .frame(width: frame.width, height: frame.height)
                        // The cover in the mini player lies flat.
                        .shadow(color: shadow.opacity(Double(max(0, 1 - closure))), radius: 18, y: 10)
                        .offset(x: frame.minX, y: frame.minY)
                        .opacity(isArriving ? 1 : Double(PlayerHeroPath.opacity(at: closure)))
                }
                .transition(.identity)
            }
        }
    }
}
