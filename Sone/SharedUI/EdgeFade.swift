import SwiftUI

/// The wallpaper once more, above the content but only at one edge of the display. The content dissolves into it
/// before it gets below the clock, a title or the bars. A mask on the content itself would take the blur from every
/// glass surface in it.
struct WallpaperFade: View {
    enum Side {
        case top, bottom
    }

    let side: Side
    /// Nothing shines through here, measured from the edge of the display.
    let solid: CGFloat
    let soft: CGFloat

    var body: some View {
        WallpaperView()
            .mask(alignment: side == .top ? .top : .bottom) {
                VStack(spacing: 0) {
                    if side == .bottom { gradient }
                    Rectangle().frame(height: max(0, solid))
                    if side == .top { gradient }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var gradient: some View {
        // Eased, because the eye sees both ends of a straight one.
        LinearGradient(
            stops: [
                Gradient.Stop(color: .black, location: 0),
                Gradient.Stop(color: .black.opacity(0.74), location: 0.3),
                Gradient.Stop(color: .black.opacity(0.26), location: 0.7),
                Gradient.Stop(color: .clear, location: 1)
            ],
            startPoint: side == .top ? .top : .bottom,
            endPoint: side == .top ? .bottom : .top
        )
        .frame(height: soft)
    }
}

/// Below the floating bars: the content fades out behind them, down to the edge of the display.
struct BarFade: View {
    let barHeight: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let bottom = geometry.safeAreaInsets.bottom
            // Still a little transparent behind the upper bar, so that its glass has something to show.
            WallpaperFade(side: .bottom, solid: bottom + barHeight * 0.35, soft: barHeight * 0.65 + 16)
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .allowsHitTesting(false)
    }
}

/// Keeps scrolling content away from the status bar and, on screens with one, from the title bar.
private struct TopFade: ViewModifier {
    /// The first screen of a tab moves with the finger while its wallpaper stands still.
    let tab: AppTab?

    @State private var top: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { geometry in
                geometry.safeAreaInsets.top
            } action: { inset in
                top = inset
            }
            .overlay {
                if top > 0 {
                    if let tab {
                        // The large title begins right below the status bar.
                        WallpaperFade(side: .top, solid: top * 0.62, soft: top * 0.38 + 4).modifier(StillBackground(tab: tab))
                    } else {
                        WallpaperFade(side: .top, solid: top - 8, soft: 18)
                    }
                }
            }
    }
}

extension View {
    /// Between the content and its bars. Apply it outside of `clearsBars`, next to the background.
    func fadesAtTop(of tab: AppTab? = nil) -> some View { modifier(TopFade(tab: tab)) }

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
