import SwiftUI

/// Round button with one symbol, for the upper edge of the player and the lyrics.
struct RoundGlassButton: View {
    let symbolName: String
    /// Read by VoiceOver only.
    let title: String
    /// Moves symbols whose visual weight is not in the middle, in points downwards.
    var shift: CGFloat = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbolName)
                .font(.system(size: 16, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .offset(y: shift)
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.pressable)
        .glassSurface(in: Circle(), interactive: true)
        .accessibilityLabel(title)
    }
}
