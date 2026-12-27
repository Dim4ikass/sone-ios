import SwiftUI

/// A 120° arc around the lower edge of the record. SeekBar inverts its horizontal coordinate.
struct SilkMeter: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            let end = Rim.point(at: fraction, width: geo.size.width)
            ZStack {
                Rim().stroke(Color.primary.opacity(0.3), style: StrokeStyle(lineWidth: 3))
                Rim().trim(to: fraction).stroke(.tint, style: StrokeStyle(lineWidth: 4))
                Circle().fill(.primary).frame(width: 12, height: 12).position(x: end.x, y: end.y)
            }
        }
    }

    private struct Rim: Shape {
        nonisolated static func point(at fraction: Double, width: CGFloat) -> CGPoint {
            let angle = (fraction - 0.5) * 2 * Double.pi / 3
            return CGPoint(x: width * (1 + sin(angle)) / 2, y: width * (cos(angle) - 0.5) / 2)
        }

        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: Self.point(at: 0, width: rect.width))
            for i in 1...64 {
                path.addLine(to: Self.point(at: Double(i) / 64, width: rect.width))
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
