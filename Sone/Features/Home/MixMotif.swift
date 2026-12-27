import SwiftUI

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
