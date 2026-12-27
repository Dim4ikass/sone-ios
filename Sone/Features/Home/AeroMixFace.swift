import SwiftUI

/// A silver sleeve with a recessed blue tab, including the two lines below the artwork.
struct AeroMixFolder: View {
    var body: some View {
        let shell = RoundedRectangle(cornerRadius: 10, style: .continuous)
        shell.fill(LinearGradient(colors: [.white, RGB(0xB6CEEB).color, RGB(0xDCE9F9).color],
                                  startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .topLeading) {
                Capsule().fill(LinearGradient(colors: [RGB(0x32527F).color, RGB(0x95B1D7).color],
                                              startPoint: .top, endPoint: .bottom))
                    .frame(width: 92, height: 6)
                    .padding(.leading, 3)
                    .padding(.top, 1)
            }
            .overlay { shell.strokeBorder(RGB(0x7592B6).color, lineWidth: 1) }
            .shadow(color: RGB(0x002455).color.opacity(0.32), radius: 3, y: 2)
    }
}

struct AeroMixFace: View {
    let look: MixLook
    let side: CGFloat
    let symbol: String
    let title: String
    let number: Int?
    let flow: Bool
    let playing: Bool

    var body: some View {
        let label = title + (number.map { " \($0)" } ?? "")
        let letterHeight = side * min(0.118, 0.96 / CGFloat(max(1, label.count)))
        ZStack {
            LinearGradient(colors: [look.top.color, look.bottom.color], startPoint: .top, endPoint: .bottom)
                .opacity(flow ? 0.88 : (number == nil ? 0.70 : 0.42))
            if !flow {
                AeroPrintPattern(wave: false)
                    .fill(LinearGradient(colors: [.white.opacity(0.43), .clear], startPoint: .top, endPoint: .bottom))
            }
            bubble
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
            if flow { transport }
            Image(systemName: symbol)
                .font(.system(size: side * 0.095, weight: .bold))
                .foregroundStyle(Color.white)
                .shadow(color: .black.opacity(0.65), radius: 2, y: 1)
                .padding(side * 0.065)
                .frame(width: side, height: side, alignment: .topLeading)
            BlockTitle(text: label, size: letterHeight)
                .environment(\.colorScheme, .dark)
                .padding(side * 0.075)
                .frame(width: side, height: side, alignment: .bottomLeading)
            RoundedRectangle(cornerRadius: side * 0.07, style: .continuous)
                .strokeBorder(Color.white.opacity(0.8), lineWidth: side * 0.01)
        }
    }

    private var bubble: some View {
        Circle()
            .fill(LinearGradient(colors: [.white.opacity(0.44), .clear, .white.opacity(0.17)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay { Circle().strokeBorder(Color.white.opacity(0.67), lineWidth: side * 0.006) }
            .overlay {
                Capsule().fill(Color.white.opacity(0.86))
                    .frame(width: side * 0.026, height: side * 0.11)
                    .rotationEffect(.degrees(24))
                    .offset(x: -side * 0.37, y: -side * 0.17)
            }
            .frame(width: side * 0.87, height: side * 0.87)
            .offset(x: side * 0.24, y: -side * 0.25)
    }

    private var transport: some View {
        ZStack {
            AeroPrintPattern(wave: true).fill(Color.white.opacity(0.76))
                .shadow(color: RGB(0x9EFFD9).color, radius: 3)
            Circle()
                .fill(LinearGradient(colors: [.white, RGB(0x18466D).color, RGB(0xA8FFFF).color],
                                     startPoint: .top, endPoint: .bottom))
                .overlay { Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: side * 0.012) }
                .frame(width: side * 0.31, height: side * 0.31)
                .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.system(size: side * 0.12, weight: .bold))
                .foregroundStyle(RGB(0xBCFFCD).color)
                .shadow(color: .black.opacity(0.75), radius: 1, y: 1)
        }
    }
}

/// One static path per cover, with fewer dots on the small design previews.
private struct AeroPrintPattern: Shape {
    let wave: Bool

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        let side = rect.width
        if wave {
            let peaks: [CGFloat] = [1, 2, 4, 6, 4, 8, 11, 5, 6, 10, 14, 8, 5, 2]
            for (index, peak) in peaks.enumerated() {
                let x = side * (0.04 + CGFloat(index) * 0.024)
                let h = side * peak * 0.021
                for origin in [x, side - x - side * 0.009] {
                    path.addRect(CGRect(x: origin, y: (side - h) / 2, width: side * 0.009, height: h))
                }
            }
        } else {
            let count = side < 100 ? 16 : 28
            let step = side / CGFloat(count)
            for row in 0..<count {
                for column in 0..<count {
                    let x = (CGFloat(column) + 0.14) * step
                    let y = (CGFloat(row) + 0.14) * step
                    path.addEllipse(in: CGRect(x: x, y: y, width: step * 0.72, height: step * 0.72))
                }
            }
        }
        return path
    }
}
