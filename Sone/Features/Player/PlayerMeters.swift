import SwiftUI

/// Layout, labels and gesture projection use the same circle. Angles increase downwards.
struct SilkArc {
    let center: CGPoint
    let radius: CGFloat
    let start: Double
    let end: Double
    let stylus: CGPoint

    init(side: CGFloat, landscape: Bool) {
        // The record bleeds out of the corner, but the entire 44 pt seek target stays inside.
        center = CGPoint(x: side * (landscape ? 0.29 : 0.235), y: side * (landscape ? 0.22 : 0.235))
        radius = max(1, side - max(center.x, center.y) - 23)
        let disc = max(1, radius - 12)
        stylus = CGPoint(x: center.x + disc * (landscape ? 0.875 : 0.936),
                         y: center.y + disc * (landscape ? 0.365 : 0.155))
        let leftLimit = Double((23 - center.x) / radius)
        let safeAngle = acos(min(1, max(-1, leftLimit)))
        start = landscape ? min(108 * Double.pi / 180, safeAngle) : 95 * Double.pi / 180
        end = start - (landscape ? 68.0 : 72.0) * Double.pi / 180
    }

    // A long remaining time can wrap around the curve when clamped to the right edge.
    func remainingClock(side: CGFloat, width: CGFloat) -> CGPoint {
        let tip = point(1)
        let left = min(side - width, tip.x + 10)
        let dx = max(0, left - center.x)
        let bottom = center.y + max(0, radius * radius - dx * dx).squareRoot()
        return CGPoint(x: left + width / 2, y: max(tip.y + 27, bottom + 19))
    }

    var discFrame: CGRect {
        let r = max(1, radius - 12)
        return CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)
    }

    /// Keep a full-size picture label with enough vinyl for three visible groove groups.
    private static let insetRatio: CGFloat = 0.0475

    static func focusLabel(_ side: CGFloat) -> CGFloat {
        max(1, side - 16) * (1 - 2 * insetRatio)
    }

    var coverFrame: CGRect {
        let inset = discFrame.width * Self.insetRatio
        return discFrame.insetBy(dx: inset, dy: inset)
    }

    func angle(_ fraction: Double) -> Double {
        start + (end - start) * min(1, max(0, fraction))
    }

    func point(_ fraction: Double, offset: CGFloat = 0) -> CGPoint {
        let a = angle(fraction)
        return CGPoint(x: center.x + (radius + offset) * CGFloat(cos(a)),
                       y: center.y + (radius + offset) * CGFloat(sin(a)))
    }

    func fraction(at point: CGPoint) -> Double {
        // Above the centre atan2 jumps at -pi. Stay at the nearest end when the finger overshoots.
        if point.y <= center.y { return point.x < center.x ? 0 : 1 }
        let a = atan2(Double(point.y - center.y), Double(point.x - center.x))
        return min(1, max(0, (a - start) / (end - start)))
    }
}

/// One square local coordinate space for the record, its moving picture and the matching seek rail.
struct SilkPortraitVinyl: View {
    let side: CGFloat
    var landscape = false

    var body: some View {
        let arc = SilkArc(side: side, landscape: landscape)
        let disc = arc.discFrame
        let art = arc.coverFrame
        Color.clear
            .frame(width: side, height: side)
            .overlay(alignment: .topLeading) {
                Self.record(diameter: disc.width)
                    .offset(x: disc.minX, y: disc.minY)
                    .modifier(LiftControls())
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .topLeading) {
                InteractiveCover(side: art.width, spacing: 0) { track in
                    CoverView(track: track, cornerRadius: 0, showsProgress: true)
                        .frame(width: art.width, height: art.height)
                        .modifier(VinylRotation(track: track))
                        .clipped()
                }
                .clipShape(Circle())
                .offset(x: art.minX, y: art.minY)
                .frame(width: side, height: side, alignment: .topLeading)
                .modifier(ArtworkEndpoint(vinyl: art))
            }
    }

    static func record(diameter: CGFloat) -> some View {
        ZStack {
            Circle().fill(RGB(0x101115).color)
            Rings().stroke(Color.white.opacity(0.16), style: StrokeStyle(lineWidth: 0.7))
            // The light stands still while the record turns below it.
            Circle().fill(LinearGradient(stops: [
                .init(color: .clear, location: 0.30),
                .init(color: .white.opacity(0.09), location: 0.45),
                .init(color: .white.opacity(0.24), location: 0.49),
                .init(color: .clear, location: 0.59),
                .init(color: .white.opacity(0.07), location: 0.63),
                .init(color: .clear, location: 0.72)
            ], startPoint: UnitPoint(x: 0, y: 1), endPoint: UnitPoint(x: 1, y: 0)))
            Circle().strokeBorder(.black, lineWidth: 3)
            Circle().strokeBorder(Color.white.opacity(0.34), lineWidth: 1)
            Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 1).padding(diameter * 0.045)
        }
        .frame(width: diameter, height: diameter)
    }

    private struct Rings: Shape {
        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            for i in 0..<9 {
                let inset = rect.width * (0.006 + CGFloat(i) * 0.004 + CGFloat(i / 3) * 0.002)
                path.addEllipse(in: rect.insetBy(dx: inset, dy: inset))
            }
            return path
        }
    }
}

/// The contrasting rim stays local to the rail, including over patterned backgrounds.
struct SilkMeter: View {
    @Environment(\.colorScheme) private var scheme
    let fraction: Double
    var landscape: Bool
    var isHeld = false

    var body: some View {
        GeometryReader { geo in
            let arc = SilkArc(side: geo.size.width, landscape: landscape)
            let end = arc.point(fraction)
            let thumb: CGFloat = isHeld ? 24 : 17
            let edge: Color = scheme == .dark ? .black : .white
            ZStack {
                Rail(arc: arc).stroke(edge.opacity(0.8), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                Rail(arc: arc).stroke(Color.primary.opacity(0.52), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                Rail(arc: arc).trim(to: fraction).stroke(.tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                Circle().fill(.primary)
                    .frame(width: thumb, height: thumb)
                    .overlay { Circle().strokeBorder(edge, lineWidth: 1.5) }
                    .position(x: end.x, y: end.y)
            }
            // A chord between two places would leave the rail.
            .animation(nil, value: fraction)
        }
    }

    private struct Rail: Shape {
        let arc: SilkArc
        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: arc.point(0))
            for i in 1...64 {
                path.addLine(to: arc.point(Double(i) / 64))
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
        nonisolated private static let levels: [CGFloat] = (0..<87).map { index in
            let t = Double(index)
            return CGFloat(0.18 + 0.72 * abs(sin(0.19 * t) * cos(0.83 * t)))
        }

        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            let step = rect.width / CGFloat(Self.levels.count)
            for (index, level) in Self.levels.enumerated() {
                let height = rect.height * level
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
    var isHeld = false

    var body: some View {
        GeometryReader { geo in
            let thumb: CGFloat = isAero ? 28 : 16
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
                .scaleEffect(isHeld ? 1.24 : 1)
                .shadow(color: .black.opacity(0.28), radius: 3, y: 1)
                .offset(x: progress - thumb / 2)
            }
            .frame(maxHeight: .infinity)
        }
    }
}
