import SwiftUI

/// Place of the full-screen player: a sheet that is moved as a whole. Only `PlayerLift` changes it. The few views
/// that move observe it, so that the screens themselves are not built again with every step of the finger.
@MainActor
final class PlayerSheet: ObservableObject {
    /// How far the sheet is away from the open player, in its own heights: 0 is open, 1 lies below the display.
    @Published var closure: CGFloat = 1

    /// Where it can be seen, also in the middle of an animation.
    let live = LiveValue()
}

/// During a drag, a spring and a reduced-motion fade both surfaces can be visible.
/// Only settled playback needs a slower clock for the few points travelled each second.
enum PlaybackCadence {
    case stopped, moving, steady

    static func resolve(compact: Bool, mounted: Bool, settled: Bool, active: Bool) -> Self {
        guard active, compact ? !settled : mounted else { return .stopped }
        return mounted && !settled ? .moving : .steady
    }

    var interval: TimeInterval? { self == .moving ? nil : 0.1 }
}

/// Read the live engine once per meter update. A missing duration never erases a known position.
struct PlaybackSample {
    let time: TimeInterval
    let duration: TimeInterval
    let fraction: Double

    init(position: TimeInterval, duration: TimeInterval, preview: Double? = nil) {
        self.duration = duration.isFinite ? max(0, duration) : 0
        let current = position.isFinite ? max(0, position) : 0
        if self.duration > 0 {
            if let preview, preview.isFinite {
                fraction = min(1, max(0, preview))
                time = fraction * self.duration
            } else {
                time = min(current, self.duration)
                fraction = time / self.duration
            }
        } else {
            time = current
            fraction = 0
        }
    }
}

struct PlaybackClock<Content: View>: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var lift: PlayerLift
    @Environment(\.playbackCovered) private var covered
    @Environment(\.scenePhase) private var phase
    let compact: Bool
    let scrub: SeekDrag?
    let content: (PlaybackSample) -> Content

    init(compact: Bool = false, scrub: SeekDrag? = nil, @ViewBuilder content: @escaping (PlaybackSample) -> Content) {
        self.compact = compact
        self.scrub = scrub
        self.content = content
    }

    var body: some View {
        let preview = scrub?.preview(in: audio.queue)
        let cadence = PlaybackCadence.resolve(compact: compact, mounted: lift.mounted, settled: lift.settled,
                                              active: audio.isPlaying && phase == .active && !covered && preview == nil)
        TimelineView(.animation(minimumInterval: cadence.interval, paused: cadence == .stopped)) { _ in
            let sample = PlaybackSample(position: audio.currentTime, duration: audio.duration, preview: preview)
            content(sample)
                .animation(nil, value: sample.fraction)
        }
    }
}

/// The numbers of the sheet, without any view.
enum SheetMotion {
    private static let closingDistance: CGFloat = 110
    private static let closingProjection: CGFloat = 150
    /// A flick up means "stay", however far the sheet has been pulled.
    private static let openingVelocity: CGFloat = -300

    /// Only round the exposed edge. The lower corners stay below the viewport.
    static func cornerRadius(offset: CGFloat) -> CGFloat { min(24, max(0, offset)) }

    /// Keep a full-bleed rectangle throughout the gesture, including spring overshoot.
    static func translation(_ closure: CGFloat, height: CGFloat) -> CGFloat {
        min(1, max(0, closure)) * height
    }

    /// Uncover the dock while the artwork is still travelling. Both layers
    /// derive their opacity from the interpolated closure, including on reversal.
    static func opacity(at closure: CGFloat, fades: Bool, docked: Bool) -> CGFloat {
        if fades { return 1 - min(1, max(0, closure)) }
        let start: CGFloat = docked ? 0.35 : 0.43
        return 1 - ArtworkPath.smooth((closure - start) / (ArtworkPath.arrival - start))
    }

    static func dockOpacity(_ closure: CGFloat, reduced: Bool) -> CGFloat {
        reduced ? min(1, max(0, closure)) : ArtworkPath.smooth((closure - 0.36) / 0.54)
    }

    static func opens(_ value: PanValue?) -> Bool {
        guard let value else { return false }
        return Motion.projected(value.translation.y, velocity: value.velocity.y) <= -40
    }

    /// When a moving sheet is caught, only the new pull counts toward reversing its direction.
    static func resumesOpen(start: CGFloat, translation: CGFloat, velocity: CGFloat) -> Bool {
        let pull = Motion.projected(translation, velocity: velocity)
        return abs(pull) >= 40 ? pull < 0 : start < 0.5
    }

    /// Whether the player closes when the finger lets go.
    static func closes(offset: CGFloat, velocity: CGFloat) -> Bool {
        guard velocity > openingVelocity else { return false }
        return offset > closingDistance || Motion.projected(offset, velocity: velocity) > closingProjection
    }
}

/// Only the moving sheet and dock observe the pan. In particular the gesture
/// recognizer and the view that hosts the player don't need updating with every drag sample.
struct MovingPlayer: ViewModifier {
    @ObservedObject var sheet: PlayerSheet
    @ObservedObject var slots: ArtworkSlots
    @EnvironmentObject private var lift: PlayerLift
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    let height: CGFloat
    let fades: Bool
    var docked = false

    func body(content: Content) -> some View {
        let track = lift.mounted && radio.station == nil ? audio.currentTrack : nil
        content
            .coordinateSpace(.named(ArtworkSlots.surface))
            .modifier(SheetPlace(closure: sheet.closure, height: height, fades: fades, docked: docked,
                                 live: sheet.live, path: slots.path, track: track, slots: slots, mounted: lift.mounted))
            .onChange(of: lift.mounted && track == nil && radio.station == nil, initial: true) { _, empty in
                // Either source may disappear mid-lift. A paused queue still owns the player.
                if empty { lift.dismissIfEmpty(track: audio.currentTrack, live: radio.station != nil, router: router) }
            }
            .overlay {
                Color.clear
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { slots.host = $0 }
                    .allowsHitTesting(false)
            }
    }
}

/// A single animation sample controls the sheet, both artwork endpoints and controls.
/// This also works when the expanded view first mounts during a running animation.
struct SheetPlace: ViewModifier, Animatable {
    var closure: CGFloat
    let height: CGFloat
    let fades: Bool
    let docked: Bool
    let live: LiveValue
    let path: ArtworkPath?
    let track: Track?
    let slots: ArtworkSlots
    let mounted: Bool

    var animatableData: CGFloat {
        get { closure }
        set { closure = newValue }
    }

    func body(content: Content) -> some View {
        // Record the actual interpolated position without a second animatable modifier.
        let t = min(1, max(0, closure))
        let _ = live.value = t
        let offset = fades ? 0 : SheetMotion.translation(t, height: height)
        let anchored = track != nil && path != nil && !fades
        let flying = ArtworkPath.travelling(t, mounted: anchored, reduced: fades)
        content
            .environment(\.artworkTravelling, flying || (!anchored && track != nil && t > ArtworkPath.handoff))
            .environment(\.liftHeaderOpacity, anchored ? ArtworkPath.headerOpacity(t) : 1)
            // The moving clip reveals a stationary wallpaper. Both offsets use this
            // exact presentation sample, even when a spring is caught mid-flight.
            .background {
                if mounted {
                    PlayerBackdrop(studio: docked, live: track == nil)
                        .offset(y: -offset)
                        .transition(.identity)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: SheetMotion.cornerRadius(offset: offset), style: .continuous))
            .offset(y: offset)
            .opacity(SheetMotion.opacity(at: t, fades: fades, docked: docked))
            .overlay {
                if flying, let path, let track {
                    let image = slots.displayed(for: track)
                    ArtworkFlight(studio: docked, path: path, picture: image, closure: t, travel: height)
                        .id(track.id)
                        .transition(.identity)
                }
            }
    }
}

/// Keep the measured mini frame stationary. Only the dock content fades.
struct PlayerDock: ViewModifier {
    @EnvironmentObject private var lift: PlayerLift
    @Environment(\.accessibilityReduceMotion) private var reduced

    func body(content: Content) -> some View {
        content.modifier(AnimatedDock(sheet: lift.sheet, reduced: reduced))
    }
}

private struct AnimatedDock: ViewModifier {
    @ObservedObject var sheet: PlayerSheet
    let reduced: Bool

    func body(content: Content) -> some View {
        content.modifier(DockVisibility(closure: sheet.closure, reduced: reduced))
    }
}

private struct DockVisibility: ViewModifier, Animatable {
    var closure: CGFloat
    let reduced: Bool

    var animatableData: CGFloat {
        get { closure }
        set { closure = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(SheetMotion.dockOpacity(closure, reduced: reduced))
    }
}
