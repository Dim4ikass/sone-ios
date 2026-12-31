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
            .scaleEffect(configuration.isPressed && isEnabled && !reduceMotion ? scale : 1)
            .animation(configuration.isPressed ? Motion.tabPress : spring, value: configuration.isPressed)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.35)
            .animation(configuration.isPressed ? nil : Motion.tabPress, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, down in
                if down && isEnabled && isHaptic && design == .blockworld && UserDefaults.standard.bool(forKey: BlockTap.key) {
                    Task { await BlockTap.shared.play() }
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, isPressed in
                isEnabled && isHaptic && isPressed
            }
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
    static func pressable(haptic: Bool) -> PressableButtonStyle { PressableButtonStyle(isHaptic: haptic) }
    /// The buttons that steer the music: they give way further and spring back, and the tap is felt.
    static var control: PressableButtonStyle { PressableButtonStyle(isHaptic: true, scale: 0.96, spring: Motion.press) }
}

extension View {
    /// Only user actions advance this counter. Queue changes and cancelled gestures are silent.
    func playbackFeedback(trigger: Int) -> some View {
        sensoryFeedback(.impact(weight: .light), trigger: trigger) { _, _ in
            !ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }
}

/// Highlight on contact, commit the click and the light impact together on activation.
struct PlaybackButton<Label: View>: View {
    @Environment(\.appDesign) private var design
    @State private var activations = 0
    private let action: () -> Void
    private let label: Label

    init(action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button {
            activations += 1
            action()
            if design == .blockworld && UserDefaults.standard.bool(forKey: BlockTap.key) {
                Task { await BlockTap.shared.play() }
            }
        } label: { label }
        .buttonStyle(PressableButtonStyle(scale: 0.96, spring: Motion.press))
        .playbackFeedback(trigger: activations)
    }
}
