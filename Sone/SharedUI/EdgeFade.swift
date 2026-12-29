import SwiftUI

/// Only the edge strip samples the content beneath the floating mini-player and tab bar.
struct BarFade: View {
    let barHeight: CGFloat
    var tint: Color?

    var body: some View {
        GeometryReader { geometry in
            let bottom = geometry.safeAreaInsets.bottom
            if barHeight > 0 {
                ProgressiveBlur(covered: bottom + barHeight, bottom: true, reach: 30, tint: tint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .offset(y: bottom)
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .allowsHitTesting(false)
    }
}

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
