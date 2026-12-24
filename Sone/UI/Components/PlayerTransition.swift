import SwiftUI

private struct PlayerNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    /// Connects the mini players with the full-screen player.
    var playerNamespace: Namespace.ID? {
        get { self[PlayerNamespaceKey.self] }
        set { self[PlayerNamespaceKey.self] = newValue }
    }
}

extension View {
    /// The mini player with this ID can grow into the full-screen player.
    func playerTransitionSource(id: UUID) -> some View {
        modifier(PlayerTransitionSource(id: id))
    }

    /// Grows out of the mini player and follows the finger back into it. Without a source the sheet
    /// slides up as usual.
    @ViewBuilder
    func playerTransition(from source: UUID?, in namespace: Namespace.ID) -> some View {
        if let source {
            navigationTransition(.zoom(sourceID: source, in: namespace))
        } else {
            self
        }
    }
}

private struct PlayerTransitionSource: ViewModifier {
    @Environment(\.playerNamespace) private var namespace

    let id: UUID

    func body(content: Content) -> some View {
        if let namespace {
            content.matchedTransitionSource(id: id, in: namespace) { source in
                source.clipShape(RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous))
            }
        } else {
            content
        }
    }
}
