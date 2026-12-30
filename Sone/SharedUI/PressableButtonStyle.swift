import SwiftUI

/// Reacts on touch down. With Reduce Motion the button only dims.
struct PressableButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.appDesign) private var design

    /// A light tap in the hand. Not for rows of a list, where every start of scrolling would be felt.
    var isHaptic = false
    var scale: CGFloat = 0.96
    var spring = Motion.snappy

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .animation(configuration.isPressed ? Motion.tabPress : spring, value: configuration.isPressed)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.35)
            .animation(configuration.isPressed ? nil : Motion.tabPress, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, down in
                if down && isEnabled && isHaptic && design == .blockworld && UserDefaults.standard.bool(forKey: BlockTap.key) {
                    Task { await BlockTap.shared.play() }
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, isPressed in
                isHaptic && isPressed
            }
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
    static func pressable(haptic: Bool) -> PressableButtonStyle { PressableButtonStyle(isHaptic: haptic) }
    /// The buttons that steer the music: they give way further and spring back, and the tap is felt.
    static var control: PressableButtonStyle { PressableButtonStyle(isHaptic: true, scale: 0.92, spring: Motion.press) }
}
