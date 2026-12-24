import SwiftUI

/// The mini player grows into the full-screen player and takes it back in, following the finger.
private enum PlayerTransition {
    static let id = "player"
}

extension View {
    /// Marks the mini player.
    func playerTransitionSource(in namespace: Namespace.ID) -> some View {
        matchedTransitionSource(id: PlayerTransition.id, in: namespace) { source in
            source.clipShape(RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous))
        }
    }

    /// Marks the full-screen player.
    func playerTransition(in namespace: Namespace.ID) -> some View {
        navigationTransition(.zoom(sourceID: PlayerTransition.id, in: namespace))
    }
}
