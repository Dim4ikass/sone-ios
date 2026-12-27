import SwiftUI

/// The material behind the artist picture. Static shapes only: the covers scroll in a long row.
struct MixBackdrop: View {
    let design: AppDesignStyle
    let look: MixLook

    var body: some View {
        ZStack {
            LinearGradient(colors: [look.top.color, look.bottom.color], startPoint: UnitPoint(x: 0, y: 0), endPoint: UnitPoint(x: 1, y: 1))
            motif
        }
    }

    @ViewBuilder private var motif: some View {
        switch design {
        // Their pictures fill the whole cover, the motif lies on top of them in `MixFinish`.
        case .liquidGlass, .neon, .swiss:
            EmptyView()
        case .scrapbook:
            MixPattern(motif: .specks).fill(Color.black.opacity(0.12))
        case .blockworld:
            MixPattern(motif: .blocks).fill(Color.black.opacity(0.14))
        case .silk, .aura:
            FlowRibbon().stroke(look.top.color.opacity(0.35), style: StrokeStyle(lineWidth: 0.7))
            MixPattern(motif: .grooves).stroke(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 0.6))
        case .aero:
            MixPattern(motif: .wave)
                .fill(LinearGradient(colors: [RGB(0x8EF06B).color, RGB(0x00A99D).color],
                                     startPoint: UnitPoint(x: 0, y: 0), endPoint: UnitPoint(x: 1, y: 1)))
            MixPattern(motif: .bubbles).fill(Color.white.opacity(0.24))
            MixPattern(motif: .bubbles).stroke(Color.white.opacity(0.75), style: StrokeStyle(lineWidth: 1))
        case .milk:
            MixPattern(motif: .drops).fill(Color.white.opacity(0.5))
        }
    }
}

/// What lies over the picture and ties it to the material of the design.
struct MixFinish: View {
    let design: AppDesignStyle
    let look: MixLook
    let cornerRadius: CGFloat
    let side: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        switch design {
        case .liquidGlass:
            // Colored liquid rises from below, a lens in the same light sits in the corner.
            LinearGradient(colors: [.clear, look.bottom.color.opacity(0.82)], startPoint: .center, endPoint: .bottom)
            MixPattern(motif: .lenses).fill(look.top.color.opacity(0.3))
            MixPattern(motif: .lenses).stroke(Color.white.opacity(0.5), style: StrokeStyle(lineWidth: 1))
            shape.strokeBorder(Color.white.opacity(0.38), lineWidth: 1)
        case .scrapbook:
            // A strip of tape holds the print.
            Rectangle()
                .fill(RGB(0xF6EBD3).color.opacity(0.8))
                .frame(width: side * 0.34, height: side * 0.085)
                .rotationEffect(.degrees(-4))
                .frame(width: side, height: side, alignment: .top)
                .offset(y: side * 0.018)
        case .blockworld:
            shape.strokeBorder(Color.black.opacity(0.75), lineWidth: side * 0.025)
        case .silk, .aura:
            shape.strokeBorder(look.top.color.opacity(0.45), lineWidth: 0.8)
        case .neon, .swiss:
            MixPattern(motif: .ticks).fill(look.top.color.opacity(0.85))
            RoundedRectangle(cornerRadius: max(2, cornerRadius - side * 0.03), style: .continuous)
                .strokeBorder(look.top.color, lineWidth: 1.5)
                .padding(side * 0.03)
                .shadow(color: look.top.color.opacity(0.85), radius: 4)
        case .aero:
            LinearGradient(colors: [.white.opacity(0.34), .clear], startPoint: .top, endPoint: .center)
            shape.strokeBorder(Color.white.opacity(0.65), lineWidth: 1.5)
        case .milk:
            shape.strokeBorder(Color.white.opacity(0.8), lineWidth: side * 0.018)
        }
    }
}

private struct MixPattern: Shape {
    enum Motif { case lenses, specks, blocks, grooves, ticks, wave, bubbles, drops }
    let motif: Motif

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        let side = rect.width
        /// Center and diameter as fractions of the side.
        func circle(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat) {
            path.addEllipse(in: CGRect(x: (x - size / 2) * side, y: (y - size / 2) * side,
                                       width: size * side, height: size * side))
        }
        func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
            path.addRect(CGRect(x: x * side, y: y * side, width: width * side, height: height * side))
        }
        switch motif {
        case .lenses:
            circle(0.98, 0.04, 0.56)
            circle(0.02, 0.67, 0.3)
        case .specks:
            for index in 0..<48 {
                circle(CGFloat(index * 37 % 101) / 101, CGFloat(index * 59 % 97) / 97, 0.014)
            }
        case .blocks:
            let unit: CGFloat = 0.125
            for row in 0..<8 {
                for column in 0..<8 where (row * 5 + column * 3) % 7 < 3 {
                    box(CGFloat(column) * unit, CGFloat(row) * unit, unit, unit)
                }
            }
        case .grooves:
            for ring in 0..<5 {
                circle(0.5, 0.39, 0.74 + CGFloat(ring) * 0.085)
            }
        case .ticks:
            for index in 0..<8 {
                let height = 0.08 + CGFloat(index * 5 % 8) * 0.045
                box(0.06, 0.25 + CGFloat(index) * 0.06, height * 0.45, 0.018)
                box(0.94 - height * 0.45, 0.25 + CGFloat(index) * 0.06, height * 0.45, 0.018)
            }
        case .wave:
            path.move(to: CGPoint(x: 0, y: side * 0.6))
            path.addCurve(to: CGPoint(x: side, y: side * 0.52),
                          control1: CGPoint(x: side * 0.32, y: side * 0.42),
                          control2: CGPoint(x: side * 0.63, y: side * 0.78))
            path.addLine(to: CGPoint(x: side, y: side))
            path.addLine(to: CGPoint(x: 0, y: side))
        case .bubbles:
            circle(0.9, 0.2, 0.22)
            circle(0.96, 0.43, 0.09)
            circle(0.07, 0.56, 0.15)
            circle(0.12, 0.4, 0.06)
        case .drops:
            circle(0.04, 0.3, 0.42)
            circle(0.98, 0.6, 0.5)
            circle(0.86, 0.04, 0.22)
        }
        return path
    }
}
