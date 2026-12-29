import SwiftUI

extension View {
    /// For carousels that run to the edges of the display: their cards fade out within the margin. Not for glass,
    /// which loses its blur below a mask.
    func fadesAtSides(margin: CGFloat = Metrics.margin) -> some View {
        mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: margin)
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: margin)
            }
            .padding(.horizontal, -margin)
            // Room for shadows and for a card that is being pressed.
            .padding(.vertical, -margin)
        }
    }
}
