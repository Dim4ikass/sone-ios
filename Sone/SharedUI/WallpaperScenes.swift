import SwiftUI

/// Draws the wallpapers that need no picture. All of them stand still, so they cost nothing after the first frame.
struct WallpaperSceneView: View {
    let scene: WallpaperScene

    var body: some View {
        switch scene.kind {
        case .gradient:
            LinearGradient(
                colors: [scene.tones[0].color, scene.tones[0].mixed(with: scene.base, amount: 0.62).color, scene.base.color],
                startPoint: .top, endPoint: .bottom
            )
        case .horizon:
            GeometryReader { proxy in
                VStack(spacing: 0) {
                    scene.base.color.frame(height: (proxy.size.height * 0.68).rounded())
                    scene.tones[0].color
                }
            }
        }
    }
}
