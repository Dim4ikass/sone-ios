import SwiftUI

/// Round button with one symbol, for the player and the lyrics.
struct RoundGlassButton: View {
    let symbolName: String
    /// Read by VoiceOver only.
    let title: String
    /// Moves symbols whose visual weight is not in the middle, in points downwards.
    var shift: CGFloat = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            RoundGlassIcon(symbolName: symbolName, shift: shift)
        }
        .roundGlass(title)
    }
}

/// Hands a text or a link to another app. Looks like `RoundGlassButton`.
struct RoundShareButton: View {
    /// A link is offered as such, everything else as text.
    let url: URL?
    let text: String
    let title: String

    var body: some View {
        Group {
            // The arrow lifts the box, so its middle is too high.
            if let url {
                ShareLink(item: url) { RoundGlassIcon(symbolName: "square.and.arrow.up", shift: -1) }
            } else {
                ShareLink(item: text) { RoundGlassIcon(symbolName: "square.and.arrow.up", shift: -1) }
            }
        }
        .roundGlass(title)
    }
}

private struct RoundGlassIcon: View {
    let symbolName: String
    let shift: CGFloat

    var body: some View {
        Image(systemName: symbolName)
            .font(.system(size: 16, weight: .semibold))
            .contentTransition(.symbolEffect(.replace))
            .offset(y: shift)
            .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
            .contentShape(Circle())
    }
}

private extension View {
    func roundGlass(_ title: String) -> some View {
        buttonStyle(.pressable(haptic: true))
            .glassSurface(in: Circle(), interactive: true)
            .accessibilityLabel(title)
    }
}
