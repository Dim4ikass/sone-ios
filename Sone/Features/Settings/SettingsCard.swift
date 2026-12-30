import SwiftUI

/// A separate surface for one setting or a small group of related controls.
private struct SettingsCard: ViewModifier {
    @EnvironmentObject private var choice: InterfaceChoice
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let verticalPadding: CGFloat

    func body(content: Content) -> some View {
        let inset = content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Metrics.margin)
            .padding(.vertical, verticalPadding)
        if choice.mode == .studio {
            inset.background(Studio.panel.opacity(reduceTransparency ? 1 : 0.84),
                             in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            inset.glassPanel(isLong: true)
        }
    }
}

extension View {
    func settingsCard(verticalPadding: CGFloat = Metrics.margin) -> some View {
        modifier(SettingsCard(verticalPadding: verticalPadding))
    }
}
