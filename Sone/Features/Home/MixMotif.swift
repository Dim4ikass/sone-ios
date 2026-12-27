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
        case .liquidGlass, .neon, .swiss, .scrapbook, .aero:
            EmptyView()
        case .blockworld:
            MixPattern(motif: .blocks).fill(Color.black.opacity(0.14))
        case .silk, .aura:
            FlowRibbon().stroke(look.top.color.opacity(0.35), style: StrokeStyle(lineWidth: 0.7))
            MixPattern(motif: .grooves).stroke(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 0.6))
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
            LinearGradient(colors: [.clear, look.bottom.color.opacity(0.82)], startPoint: .center, endPoint: .bottom)
            shape.strokeBorder(Color.white.opacity(0.38), lineWidth: 1)
        case .scrapbook, .aero:
            EmptyView()
        case .blockworld:
            shape.strokeBorder(Color.black.opacity(0.75), lineWidth: side * 0.025)
        case .silk, .aura:
            shape.strokeBorder(look.top.color.opacity(0.45), lineWidth: 0.8)
        case .neon, .swiss:
            RoundedRectangle(cornerRadius: max(2, cornerRadius - side * 0.03), style: .continuous)
                .strokeBorder(look.top.color, lineWidth: 1.5)
                .padding(side * 0.03)
                .shadow(color: look.top.color.opacity(0.85), radius: 4)
        case .milk:
            shape.strokeBorder(Color.white.opacity(0.8), lineWidth: side * 0.018)
        }
    }
}

private struct MixPattern: Shape {
    enum Motif { case blocks, grooves, drops }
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
        case .drops:
            circle(0.04, 0.3, 0.42)
            circle(0.98, 0.6, 0.5)
            circle(0.86, 0.04, 0.22)
        }
        return path
    }
}
