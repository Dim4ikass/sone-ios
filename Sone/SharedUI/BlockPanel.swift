import SwiftUI

private struct BlockNightKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var blockNightPalette: Bool {
        get { self[BlockNightKey.self] }
        set { self[BlockNightKey.self] = newValue }
    }
}

/// A constant number of faces even for long lists.
struct BlockPanel: View {
    @Environment(\.blockNightPalette) private var night

    var body: some View {
        let lit = RGB(night ? 0x3B3855 : 0x523B28).color
        let shaded = RGB(night ? 0x1C1F30 : 0x302318).color
        Rectangle()
            .fill(LinearGradient(colors: [lit, shaded], startPoint: .top, endPoint: .bottom))
            .overlay { BlockBevel(depth: 4) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// One light source, upper left. The lower lip is deeper than the receding sides.
struct BlockBevel: View {
    let depth: CGFloat

    var body: some View {
        ZStack {
            Face(depth: depth, lit: true).fill(Color.white.opacity(0.27))
            Face(depth: depth, lit: false).fill(Color.black.opacity(0.44))
            Rectangle().strokeBorder(Color.black.opacity(0.88), lineWidth: 1.5)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct Face: Shape {
        let depth: CGFloat
        let lit: Bool

        nonisolated func path(in rect: CGRect) -> Path {
            let d = min(depth, rect.width / 3, rect.height / 4)
            let w = rect.width, h = rect.height
            var path = Path()
            path.move(to: CGPoint(x: 0, y: h))
            path.addLine(to: CGPoint(x: lit ? 0 : w, y: lit ? 0 : h))
            path.addLine(to: CGPoint(x: w, y: 0))
            path.addLine(to: CGPoint(x: w - d, y: d))
            path.addLine(to: CGPoint(x: lit ? d : w - d, y: lit ? d : h - d * 1.5))
            path.addLine(to: CGPoint(x: d, y: h - d * 1.5))
            path.addLine(to: CGPoint(x: 0, y: h))
            return path
        }
    }
}

/// An original turf cube. Local 8×8 coordinates are projected onto the three visible planes.
struct BlockCube: View {
    var body: some View {
        ZStack {
            Tile(plane: .left, layer: .base).fill(RGB(0xAB6D41).color)
            Tile(plane: .right, layer: .base).fill(RGB(0x704128).color)
            Tile(plane: .left, layer: .stone).fill(RGB(0x814729).color)
            Tile(plane: .right, layer: .stone).fill(RGB(0x512F22).color)
            Tile(plane: .left, layer: .sod).fill(RGB(0x70AA38).color)
            Tile(plane: .right, layer: .sod).fill(RGB(0x387334).color)
            Tile(plane: .top, layer: .base).fill(RGB(0x93CF46).color)
            Tile(plane: .top, layer: .stone).fill(RGB(0xB6E65C).color)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct Tile: Shape {
        enum Plane { case left, right, top }
        enum Layer { case base, stone, sod }
        let plane: Plane
        let layer: Layer

        nonisolated func path(in rect: CGRect) -> Path {
            let w = rect.width / 16, h = rect.height / 16
            func project(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
                switch plane {
                case .left: return CGPoint(x: u * w, y: (4 + u / 2 + v) * h)
                case .right: return CGPoint(x: (8 + u) * w, y: (8 - u / 2 + v) * h)
                case .top: return CGPoint(x: (8 + u - v) * w, y: (u + v) * h / 2)
                }
            }
            var path = Path()
            func patch(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
                path.move(to: project(x, y))
                path.addLine(to: project(x + width, y))
                path.addLine(to: project(x + width, y + height))
                path.addLine(to: project(x, y + height))
                path.addLine(to: project(x, y))
            }
            switch layer {
            case .base:
                patch(0, 0, 8, 8)
            case .stone:
                patch(1, 4, 2, 1)
                patch(3, 6, 1, 1)
                patch(5, 3, 2, 1)
                patch(6, 5, 1, 2)
                patch(2, 1, 2, 1)
            case .sod:
                patch(0, 0, 8, 2)
                patch(1, 2, 1, 1)
                patch(3, 2, 2, 2)
                patch(7, 2, 1, 1)
            }
            return path
        }
    }
}
