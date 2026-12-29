import SwiftUI

/// A separate surface for one setting or a small group of related controls.
private struct SettingsCard: ViewModifier {
    @EnvironmentObject private var choice: InterfaceChoice
    @Environment(\.solidSurfaces) private var solid
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let inset = content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Metrics.margin)
        if choice.mode == .studio {
            inset.background(Studio.panel.opacity(solid || reduceTransparency ? 1 : 0.84),
                             in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            inset.glassPanel(isLong: true)
        }
    }
}

extension View {
    func settingsCard() -> some View { modifier(SettingsCard()) }
}
