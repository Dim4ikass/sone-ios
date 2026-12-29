import SwiftUI

/// Layout, labels and gesture projection use the same circle. Angles increase downwards.
struct SilkArc {
    let center: CGPoint
    let radius: CGFloat
    let start: Double
    let end: Double

    init(side: CGFloat, landscape: Bool) {
        center = landscape ? CGPoint(x: -0.12 * side, y: 0.5 * side)
                           : CGPoint(x: -0.16 * side, y: -0.52 * side)
        radius = max(1, side * (landscape ? 1.04 : 1.49))
        if landscape {
            start = asin(0.39 / 1.04)
            end = -start
        } else {
            start = acos(0.26 / 1.49)
            end = acos(1.07 / 1.49)
        }
    }

    var discFrame: CGRect {
        let r = radius * 0.968
        return CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)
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
        let a = atan2(Double(point.y - center.y), Double(point.x - center.x))
        return min(1, max(0, (a - start) / (end - start)))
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
    var landscape = false

    var body: some View {
        let frame = SilkArc(side: side, landscape: landscape).discFrame
        Color.clear
            .frame(width: side, height: side)
            .overlay(alignment: .topLeading) {
                record(diameter: frame.width)
                    .offset(x: frame.minX, y: frame.minY)
                    // Only the slot of the cover is touched, not what reaches below the header.
                    .allowsHitTesting(false)
            }
            // Crop each artwork independently before the paging strip moves.
            .padding(.top, side)
            .clipped()
            .padding(.top, -side)
    }

    private func record(diameter: CGFloat) -> some View {
        ZStack {
            Circle().fill(.black)
            picture.padding(diameter * 0.024)
            Rings().stroke(Color.white.opacity(0.09), style: StrokeStyle(lineWidth: 0.6))
            // The light stands still while the record turns below it.
            Circle().fill(LinearGradient(stops: [
                .init(color: .clear, location: 0.3),
                .init(color: .white.opacity(0.14), location: 0.5),
                .init(color: .clear, location: 0.7)
            ], startPoint: UnitPoint(x: 0, y: 1), endPoint: UnitPoint(x: 1, y: 0)))
            Circle().strokeBorder(.black, lineWidth: 1.5)
            Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        }
        .frame(width: diameter, height: diameter)
    }

    private var picture: some View {
        // The neighbors of a swipe lie upright, so that the next record does not jump when it takes over.
        let isCurrent = track?.id == audio.currentTrack?.id
        let moving = isCurrent && audio.isPlaying && !visualsPaused && phase == .active && !reduced
            && !ProcessInfo.processInfo.isLowPowerModeEnabled
        let cover = CoverView(track: track, cornerRadius: 0, showsProgress: true).clipShape(Circle())
        // At 4 degrees per second a 550pt radius moves about 1.3pt per frame.
        return TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { _ in
            cover.rotationEffect(.degrees(reduced || !isCurrent ? 0 : audio.currentTime * 4))
        }
    }

    private struct Rings: Shape {
        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            for i in 0..<3 {
                let inset = rect.width * (0.005 + CGFloat(i) * 0.007)
                path.addEllipse(in: rect.insetBy(dx: inset, dy: inset))
            }
            return path
        }
    }
}

/// The curved seek rail around the lower right of the record. Drawn in the slot of the cover.
struct SilkMeter: View {
    let fraction: Double
    var landscape: Bool
    var isHeld = false

    var body: some View {
        GeometryReader { geo in
            let arc = SilkArc(side: geo.size.width, landscape: landscape)
            let end = arc.point(fraction)
            let thumb: CGFloat = isHeld ? 20 : 14
            ZStack {
                Rail(arc: arc).stroke(Color.primary.opacity(0.3), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                Rail(arc: arc).trim(to: fraction).stroke(.tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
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
    var isHeld = false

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
                .scaleEffect(isHeld ? 1.24 : 1)
                .shadow(color: .black.opacity(0.28), radius: 3, y: 1)
                .offset(x: progress - thumb / 2)
            }
            .frame(maxHeight: .infinity)
        }
    }
}
