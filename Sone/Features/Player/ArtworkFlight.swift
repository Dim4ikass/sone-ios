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

    /// Keep the native composition until the controls have cleared the image.
    static let handoff: CGFloat = 0.50

    /// Reach the mini before its text or buttons are exposed behind the moving sheet.
    func progress(_ closure: CGFloat, travel: CGFloat) -> CGFloat {
        let arrival = min(1, max(Self.handoff + 0.01, mini.minY / max(1, travel)))
        return min(1, max(0, (closure - Self.handoff) / (arrival - Self.handoff)))
    }

    /// The sheet and the artwork share their translation through the handoff frame.
    func frame(at closure: CGFloat, travel: CGFloat) -> CGRect {
        let p = progress(closure, travel: travel)
        if p == 1 { return mini }
        let start = full.offsetBy(dx: 0, dy: min(Self.handoff, max(0, closure)) * travel)
        return CGRect(x: start.minX + (mini.minX - start.minX) * p,
                      y: start.minY + (mini.minY - start.minY) * p,
                      width: start.width + (mini.width - start.width) * p,
                      height: start.height + (mini.height - start.height) * p)
    }

    func clipTop(at closure: CGFloat, travel: CGFloat) -> CGFloat {
        let p = progress(closure, travel: travel)
        let top = min(Self.handoff, max(0, closure)) * travel
        return top + (mini.minY - top) * p
    }

    static func headerOpacity(_ closure: CGFloat) -> Double {
        Double(max(0, min(1, (handoff - closure) / (handoff - 0.36))))
    }

    /// The same interpolated sample chooses both the endpoint and the moving image.
    static func travelling(_ closure: CGFloat, mounted: Bool, reduced: Bool) -> Bool {
        mounted && !reduced && closure > handoff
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
    @State private var origin: Double?
    let studio: Bool
    let path: ArtworkPath
    let picture: UIImage
    let closure: CGFloat
    let travel: CGFloat

    var body: some View {
        let t = path.progress(closure, travel: travel)
        let frame = path.frame(at: closure, travel: travel)
        let vinyl = !studio && design == .silk
        let time = vinyl ? audio.currentTime : 0
        let angle = vinyl ? ArtworkPath.angle(time: time, origin: origin ?? time, closure: t) : 0
        let progress = vinyl ? max(0, t * 2 - 1) : t
        let start = vinyl ? frame.width / 2 : corner
        let end = studio ? Studio.radius : MiniPlayer.coverRadius
        let radius = start + (end - start) * progress
        Image(uiImage: picture).resizable().scaledToFill()
            .frame(width: path.full.width, height: path.full.width)
            .scaleEffect(frame.width / path.full.width)
            .rotationEffect(.degrees(angle))
            .frame(width: frame.width, height: frame.width)
            .frame(width: frame.width, height: frame.height, alignment: .top)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .circular))
            .position(x: frame.midX, y: frame.midY)
            .clipShape(FlightViewport(top: path.clipTop(at: closure, travel: travel), radius: 24 * (1 - t)))
            .onAppear { if vinyl { origin = time } }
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

/// Preserve the corner and upper crop of a full-bleed picture or oversized vinyl.
private struct FlightViewport: Shape {
    let top: CGFloat
    let radius: CGFloat

    nonisolated func path(in rect: CGRect) -> Path {
        let visible = CGRect(x: rect.minX, y: rect.minY + top, width: rect.width, height: rect.height)
        return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: visible)
    }
}
