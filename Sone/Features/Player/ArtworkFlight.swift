import SwiftUI
import UIKit

/// The expanded slot lives in the sheet's own coordinate space, before its vertical offset.
/// The mini and the flight host are measured in the window, including landscape safe areas.
@MainActor
final class ArtworkSlots: ObservableObject {
    nonisolated static let surface = "player.artwork.surface"
    @Published var mini = CGRect.zero
    let status = PlayerStatus()
    @Published var full = CGRect.zero { didSet { status.frame = full } }
    @Published var host = CGRect.zero { didSet { status.width = host.width } }

    @Published private var picture: (id: String, key: String?, image: UIImage)?

    func accept(_ image: UIImage, for track: Track) {
        guard picture?.id != track.id || picture?.key != track.coverKey || picture?.image !== image else { return }
        picture = (track.id, track.coverKey, image)
        status.display(image)
    }

    func image(for track: Track) -> UIImage? {
        guard let picture, picture.id == track.id, picture.key == track.coverKey else { return nil }
        return picture.image
    }

    private var preview: (id: String, key: String?, image: UIImage)?
    func rememberMini(_ image: UIImage?, for track: Track) {
        preview = image.map { (track.id, track.coverKey, $0) }
    }

    func displayed(for track: Track) -> UIImage? {
        if let full = image(for: track) { return full }
        guard let preview, preview.id == track.id, preview.key == track.coverKey else { return nil }
        return preview.image
    }

    func reset() {
        full = .zero
        picture = nil
        status.display(nil)
    }

    var path: ArtworkPath? {
        ArtworkPath(mini: mini, full: full, host: host)
    }
}

struct ArtworkPath: Equatable {
    let mini: CGRect
    let full: CGRect

    init?(mini: CGRect, full: CGRect, host: CGRect) {
        guard mini.width > 0, full.width > 0, host.width > 0, host.height > 0,
              host.contains(CGPoint(x: mini.midX, y: mini.midY)),
              full.height > 0, full.intersects(CGRect(origin: .zero, size: host.size)) else { return nil }
        self.mini = CGRect(x: mini.minX - host.minX, y: mini.minY - host.minY, width: mini.width, height: mini.height)
        self.full = full
    }

    // Only the fallback without a measured path needs a discrete switch.
    static let handoff: CGFloat = 0.5
    static let arrival: CGFloat = 0.96

    static func smooth(_ value: CGFloat) -> CGFloat {
        let u = min(1, max(0, value))
        return u * u * (3 - 2 * u)
    }

    func progress(_ closure: CGFloat) -> CGFloat {
        Self.smooth(closure / Self.arrival)
    }

    /// Interpolate between stationary anchors, never add the sheet translation twice.
    func frame(at closure: CGFloat, travel: CGFloat) -> CGRect {
        let p = progress(closure)
        if p == 0 { return full }
        if p == 1 { return mini }
        // The initial tangent follows the finger. Approach the dock with zero velocity.
        let u = closure / Self.arrival
        let tangent = min(max(0, mini.minY - full.minY) * 2, max(0, travel) * Self.arrival)
        let y = full.minY + (mini.minY - full.minY) * p + tangent * u * (1 - u) * (1 - u)
        return CGRect(x: full.minX + (mini.minX - full.minX) * p, y: y,
                      width: full.width + (mini.width - full.width) * p,
                      height: full.height + (mini.height - full.height) * p)
    }

    static func headerOpacity(_ closure: CGFloat) -> Double {
        Double(1 - smooth(closure / 0.28))
    }

    static func travelling(_ closure: CGFloat, mounted: Bool, reduced: Bool) -> Bool {
        mounted && !reduced && closure > 0
    }

    /// During the round part of the lift the actual record angle unwinds, at most half a turn.
    static func angle(time: Double, origin: Double, closure: CGFloat) -> Double {
        let turns = (origin / 60).rounded()
        return (time - turns * 60) * 6 * Double(min(1, max(0, 1 - closure * 2)))
    }
}

private struct ArtworkSlotKey: EnvironmentKey {
    static let defaultValue: ArtworkSlots? = nil
}

private struct TravellingKey: EnvironmentKey {
    static let defaultValue = false
}

private struct LiftHeaderKey: EnvironmentKey {
    static let defaultValue = 1.0
}

extension EnvironmentValues {
    var playerArtworkSlots: ArtworkSlots? {
        get { self[ArtworkSlotKey.self] }
        set { self[ArtworkSlotKey.self] = newValue }
    }

    var artworkTravelling: Bool {
        get { self[TravellingKey.self] }
        set { self[TravellingKey.self] = newValue }
    }

    var liftHeaderOpacity: Double {
        get { self[LiftHeaderKey.self] }
        set { self[LiftHeaderKey.self] = newValue }
    }
}

/// Controls travel with the sheet. Do not leave an invisible button or seek target.
struct LiftControls: ViewModifier {
    @Environment(\.liftHeaderOpacity) private var opacity

    func body(content: Content) -> some View {
        content.opacity(opacity)
            .allowsHitTesting(opacity == 1)
            .accessibilityHidden(opacity == 0)
    }
}

/// Measure the painted area, excluding any decorative frame. Never blend two cover layers.
struct ArtworkEndpoint: ViewModifier {
    @EnvironmentObject private var lift: PlayerLift
    @Environment(\.artworkTravelling) private var travelling
    @Environment(\.accessibilityReduceMotion) private var reduced
    var mini = false
    var inset: CGFloat = 0
    var cropHeight: CGFloat?
    var vinyl: CGRect?

    func body(content: Content) -> some View {
        if mini {
            content.modifier(MiniArtworkVisibility(mounted: lift.mounted, reduced: reduced,
                                                   sheet: lift.sheet, slots: lift.slots))
                .environment(\.miniArtworkSlots, lift.slots)
        } else {
            let margin = inset
            let crop = cropHeight
            let disc = vinyl
            content
                .environment(\.playerArtworkSlots, lift.slots)
                .onGeometryChange(for: CGRect.self) { proxy in
                    let rect = proxy.frame(in: .named(ArtworkSlots.surface))
                    if let disc { return disc.offsetBy(dx: rect.minX, dy: rect.minY) }
                    let scale = rect.width / max(1, proxy.size.width)
                    let visible = CGRect(x: rect.minX, y: rect.minY, width: rect.width,
                                         height: min(rect.height, (crop ?? proxy.size.height) * scale))
                    return visible.insetBy(dx: margin * scale, dy: margin * scale)
                } action: { frame in lift.slots.full = frame }
                .opacity(travelling ? 0 : 1)
                .animation(nil, value: travelling)
        }
    }
}

/// Without a flight (Reduce Motion or unmeasured anchors), switch at a single midpoint.
private struct MiniArtworkVisibility: ViewModifier {
    let mounted: Bool
    let reduced: Bool
    @ObservedObject var sheet: PlayerSheet
    @ObservedObject var slots: ArtworkSlots

    func body(content: Content) -> some View {
        let reserved = mounted && !reduced && slots.path != nil
        content.modifier(MiniArtworkSwitch(closure: sheet.closure, reserved: reserved))
    }
}

private struct MiniArtworkSwitch: ViewModifier, Animatable {
    var closure: CGFloat
    let reserved: Bool

    var animatableData: CGFloat {
        get { closure }
        set { closure = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(!reserved && closure > ArtworkPath.handoff ? 1 : 0)
    }
}

/// Outside the moving horizontal strip, so its neighbor cannot replace the anchor.
struct MiniArtworkAnchor: View {
    @EnvironmentObject private var lift: PlayerLift
    var body: some View {
        Color.clear.frame(width: 44, height: 44)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { lift.slots.mini = $0 }
            .onDisappear { lift.slots.mini = .zero }
            .allowsHitTesting(false)
    }
}

/// Only the sheet interpolates progress. The moving image reuses the already decoded cover.
struct ArtworkFlight: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.appDesign) private var design
    let studio: Bool
    let path: ArtworkPath
    let picture: UIImage?
    let closure: CGFloat
    let travel: CGFloat

    var body: some View {
        let t = path.progress(closure)
        let frame = path.frame(at: closure, travel: travel)
        let vinyl = !studio && design == .silk
        let progress = vinyl ? max(0, t * 2 - 1) : t
        let start = vinyl ? frame.width / 2 : corner
        let end = studio ? Studio.radius : MiniPlayer.coverRadius
        let radius = start + (end - start) * progress
        let sourceSide = max(path.full.width, path.full.height)
        let side = max(frame.width, frame.height)
        let image = Group {
            if let picture { Image(uiImage: picture).resizable().scaledToFill() }
            else { CoverSkeleton() }
        }
            .frame(width: sourceSide, height: sourceSide)
            .scaleEffect(side / sourceSide)
        // Keep the vinyl clock on the visible image even when a drag pauses between samples.
        Group {
            if vinyl { image.modifier(VinylRotation(track: audio.currentTrack, flight: t)) }
            else { image }
        }
            .frame(width: side, height: side)
            .frame(width: frame.width, height: frame.height, alignment: .top)
            .modifier(NeonCoverEdge(size: !studio && design == .neon && path.full.minY <= 1 ? frame.size : nil,
                                    strength: 1 - ArtworkPath.smooth(t * 3)))
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .circular))
            .position(x: frame.midX, y: frame.midY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var corner: CGFloat {
        if studio { return Studio.radius }
        switch design {
        case .blockworld, .neon: return 0
        case .scrapbook: return 13
        case .aero: return 22
        default: return Metrics.panelRadius
        }
    }
}

private struct MiniSlotKey: EnvironmentKey {
    static let defaultValue: ArtworkSlots? = nil
}

extension EnvironmentValues {
    var miniArtworkSlots: ArtworkSlots? {
        get { self[MiniSlotKey.self] }
        set { self[MiniSlotKey.self] = newValue }
    }
}
