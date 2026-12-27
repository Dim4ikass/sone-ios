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

    var body: some View {
        let label = title + (number.map { " \($0)" } ?? "")
        let letterHeight = side * min(0.098, 0.89 / CGFloat(max(1, label.count)))
        ZStack {
            if number != nil {
                LinearGradient(colors: [look.top.color, look.bottom.color], startPoint: .top, endPoint: .bottom)
                    .opacity(0.42)
                AeroPrintPattern()
                    .fill(LinearGradient(colors: [.white.opacity(0.43), .clear], startPoint: .top, endPoint: .bottom))
                bubble
            }
            LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
            Image(systemName: symbol)
                .font(.system(size: side * 0.083, weight: .bold))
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

}

/// One static path per cover, with fewer dots on the small design previews.
private struct AeroPrintPattern: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        let side = rect.width
        let count = side < 100 ? 16 : 28
        let step = side / CGFloat(count)
        for row in 0..<count {
            for column in 0..<count {
                let x = (CGFloat(column) + 0.14) * step
                let y = (CGFloat(row) + 0.14) * step
                path.addEllipse(in: CGRect(x: x, y: y, width: step * 0.72, height: step * 0.72))
            }
        }
        return path
    }
}
