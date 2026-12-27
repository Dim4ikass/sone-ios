import SwiftUI

/// Silk portrait: the record and its seek rail share one center. Everything is measured in the square slot of the
/// cover, whose edge is `side`. Angles run clockwise from 3 o'clock, because y grows downwards.
enum SilkVinylGeometry {
    static let railGap: CGFloat = 16
    static let railInset: CGFloat = 12
    /// Width of the band around the rail that takes the finger.
    static let touchWidth: CGFloat = 44
    /// The middle of the rail points to the lower right corner.
    private static let middle = Double.pi / 4

    static func discRadius(side: CGFloat) -> CGFloat { side * 0.72 }

    static func railRadius(side: CGFloat) -> CGFloat { discRadius(side: side) + railGap }

    /// Towards the upper left, so that the record leaves the screen there.
    static func center(side: CGFloat) -> CGPoint {
        let value = side - railRadius(side: side) - railInset
        return CGPoint(x: value, y: value)
    }

    static func discFrame(side: CGFloat) -> CGRect {
        let center = center(side: side)
        let radius = discRadius(side: side)
        return CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
    }

    /// Half of the angle of the rail. Both ends keep `railInset` to an edge of the slot.
    static func halfSweep(side: CGFloat) -> Double {
        let cosine = Double((railInset - center(side: side).x) / railRadius(side: side))
        return max(0.1, acos(min(1, max(-1, cosine))) - middle)
    }

    /// 0 is at the lower left, 1 at the upper right.
    static func point(at fraction: Double, side: CGFloat, radius: CGFloat? = nil) -> CGPoint {
        let part = min(1, max(0, fraction))
        let angle = middle + halfSweep(side: side) * (1 - 2 * part)
        let center = center(side: side)
        let length = radius ?? railRadius(side: side)
        return CGPoint(x: center.x + length * CGFloat(cos(angle)), y: center.y + length * CGFloat(sin(angle)))
    }

    /// The place on the rail that lies on the ray from the center to the finger. Beyond an end it stays at that end.
    static func fraction(at point: CGPoint, side: CGFloat) -> Double {
        let center = center(side: side)
        let angle = atan2(Double(point.y - center.y), Double(point.x - center.x))
        let turn = atan2(sin(angle - middle), cos(angle - middle))
        return min(1, max(0, 0.5 - turn / (2 * halfSweep(side: side))))
    }

    /// Where a height of the slot lies within the record, from 0 at its top to 1 at its bottom.
    static func fadeLocation(slotY: CGFloat, side: CGFloat) -> CGFloat {
        let frame = discFrame(side: side)
        guard frame.height > 0 else { return 0 }
        return min(1, max(0, (slotY - frame.minY) / frame.height))
    }
}

/// An oversized picture record, cut off by the left and upper edge of the display. It takes the room of a normal cover.
struct SilkPortraitVinyl: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.visualsPaused) private var visualsPaused
    @Environment(\.scenePhase) private var phase
    let track: Track?
    let side: CGFloat

    var body: some View {
        let frame = SilkVinylGeometry.discFrame(side: side)
        Color.clear
            .frame(width: side, height: side)
            .overlay(alignment: .topLeading) {
                record(diameter: frame.width)
                    .offset(x: frame.minX, y: frame.minY)
                    // Only the slot of the cover is touched, not what reaches below the header.
                    .allowsHitTesting(false)
            }
    }

    private func record(diameter: CGFloat) -> some View {
        ZStack {
            Circle().fill(.black)
            picture.padding(7)
            Rings().stroke(Color.white.opacity(0.09), style: StrokeStyle(lineWidth: 0.6))
            // The light stands still while the record turns below it.
            Circle().fill(LinearGradient(stops: [
                .init(color: .clear, location: 0.3),
                .init(color: .white.opacity(0.14), location: 0.5),
                .init(color: .clear, location: 0.7)
            ], startPoint: UnitPoint(x: 0, y: 1), endPoint: UnitPoint(x: 1, y: 0)))
            Circle().strokeBorder(.black, lineWidth: 4)
            Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
            Circle().fill(Color.black.opacity(0.78))
                .frame(width: diameter * 0.12, height: diameter * 0.12)
                .overlay { Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 1) }
            Circle().fill(.black).frame(width: 16, height: 16)
                .overlay { Circle().strokeBorder(Color.white.opacity(0.65), lineWidth: 1) }
        }
        .frame(width: diameter, height: diameter)
        // Softens the part behind the header, so that its title stays readable.
        .mask {
            LinearGradient(stops: [
                .init(color: .white.opacity(0.12), location: SilkVinylGeometry.fadeLocation(slotY: -side * 0.42, side: side)),
                .init(color: .white.opacity(0.45), location: SilkVinylGeometry.fadeLocation(slotY: -side * 0.2, side: side)),
                .init(color: .white, location: SilkVinylGeometry.fadeLocation(slotY: side * 0.04, side: side))
            ], startPoint: .top, endPoint: .bottom)
        }
    }

    private var picture: some View {
        // The neighbors of a swipe lie upright, so that the next record does not jump when it takes over.
        let isCurrent = track?.id == audio.currentTrack?.id
        let moving = isCurrent && audio.isPlaying && !visualsPaused && phase == .active && !reduced
            && !ProcessInfo.processInfo.isLowPowerModeEnabled
        let cover = CoverView(track: track, cornerRadius: 0, showsProgress: true).clipShape(Circle())
        // At 6 degrees per second the rim of the large record moves less than 2 points per frame.
        return TimelineView(.animation(minimumInterval: 1.0 / 15, paused: !moving)) { _ in
            cover.rotationEffect(.degrees(reduced || !isCurrent ? 0 : audio.currentTime * 6))
        }
    }

    private struct Rings: Shape {
        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            for i in 0..<9 {
                let inset = 10 + CGFloat(i) * 5
                path.addEllipse(in: rect.insetBy(dx: inset, dy: inset))
            }
            return path
        }
    }
}

/// The curved seek rail around the lower right of the record. Drawn in the slot of the cover.
struct SilkMeter: View {
    let fraction: Double
    var isHeld = false

    var body: some View {
        GeometryReader { geo in
            let end = SilkVinylGeometry.point(at: fraction, side: geo.size.width)
            let thumb: CGFloat = isHeld ? 20 : 14
            ZStack {
                Rail().stroke(Color.primary.opacity(0.3), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                Rail().trim(to: fraction).stroke(.tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                Circle().fill(.primary)
                    .frame(width: thumb, height: thumb)
                    .shadow(color: .black.opacity(0.3), radius: 3)
                    .position(x: end.x, y: end.y)
            }
            // A chord between two places would leave the rail.
            .animation(nil, value: fraction)
        }
    }

    private struct Rail: Shape {
        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: SilkVinylGeometry.point(at: 0, side: rect.width))
            for i in 1...64 {
                path.addLine(to: SilkVinylGeometry.point(at: Double(i) / 64, side: rect.width))
            }
            return path
        }
    }
}

/// Decorative signal bars, no audio sampling or per-bar layout.
struct NeonMeter: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            let progress = geo.size.width * fraction
            ZStack(alignment: .leading) {
                Wave().fill(Color.primary.opacity(0.26))
                Wave().fill(.tint)
                    .mask(alignment: .leading) { Rectangle().frame(width: progress) }
                Capsule().fill(.primary).frame(width: 3).offset(x: max(0, progress - 1.5))
            }
        }
    }

    private struct Wave: Shape {
        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            let step = rect.width / 87
            for index in 0..<87 {
                let t = Double(index)
                let level = abs(sin(0.19 * t) * cos(0.83 * t))
                let height = rect.height * (0.18 + 0.72 * level)
                path.addRect(CGRect(x: CGFloat(index) * step, y: (rect.height - height) / 2,
                                    width: step * 0.56, height: height))
            }
            return path
        }
    }
}

struct LEDClock: View {
    @ScaledMetric(relativeTo: .body) private var pitch: CGFloat = 2.5
    let text: String

    var body: some View {
        Display(text: text)
            .fill(.primary)
            .frame(width: CGFloat(text.count * 4 - 1) * pitch, height: pitch * 5)
    }

    private struct Display: Shape {
        let text: String
        nonisolated static let digits: [Character: [Int]] = [
            "0": [7,5,5,5,7], "1": [2,6,2,2,7], "2": [7,1,7,4,7], "3": [7,1,7,1,7],
            "4": [5,5,7,1,1], "5": [7,4,7,1,7], "6": [7,4,7,5,7], "7": [7,1,2,2,2],
            "8": [7,5,7,5,7], "9": [7,5,7,1,7], ":": [0,2,0,2,0], "-": [0,0,7,0,0]
        ]

        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            let step = rect.height / 5
            for (i, glyph) in text.enumerated() {
                guard let rows = Self.digits[glyph] else { continue }
                for (y, bits) in rows.enumerated() {
                    for x in 0..<3 where bits & (4 >> x) != 0 {
                        path.addEllipse(in: CGRect(x: CGFloat(4 * i + x) * step, y: CGFloat(y) * step,
                                                   width: step * 0.78, height: step * 0.78))
                    }
                }
            }
            return path
        }
    }
}

struct StudioMeter: View {
    let fraction: Double
    let isAero: Bool

    var body: some View {
        GeometryReader { geo in
            let thumb: CGFloat = isAero ? 26 : 13
            let progress = geo.size.width * fraction
            ZStack(alignment: .leading) {
                ZStack(alignment: .leading) {
                    Rectangle().fill(isAero ? RGB(0x063B6B).color.opacity(0.62) : .primary.opacity(0.22))
                    Rectangle().fill(isAero ? RGB(0x8FE700).color : .primary).frame(width: progress)
                    if isAero {
                        LinearGradient(colors: [.white.opacity(0.82), .clear, .white.opacity(0.34)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                }
                .frame(height: isAero ? 11 : 4)
                .clipShape(Capsule())
                Group {
                    if isAero {
                        RoundedRectangle(cornerRadius: 5).fill(LinearGradient(
                            colors: [RGB(0x32DA21).color, RGB(0x058900).color],
                            startPoint: .top, endPoint: .bottom
                        ))
                        .overlay {
                            Rectangle().fill(LinearGradient(
                                colors: [.white, RGB(0xA7CAE8).color, RGB(0xEBFCFF).color],
                                startPoint: .top, endPoint: .bottom
                            )).padding(.horizontal, 5).padding(.vertical, 1)
                        }
                        .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(0.7), lineWidth: 1) }
                    } else {
                        Circle().fill(.primary)
                    }
                }
                .frame(width: thumb, height: isAero ? 17 : thumb)
                .shadow(color: .black.opacity(0.28), radius: 3, y: 1)
                .offset(x: progress - thumb / 2)
            }
            .frame(maxHeight: .infinity)
        }
    }
}
