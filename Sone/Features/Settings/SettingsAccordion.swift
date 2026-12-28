import SwiftUI

/// Glass panel that opens and closes with the round arrow at its right side. The whole head is the button.
struct SettingsAccordion<Content: View>: View {
    @EnvironmentObject private var localization: LocalizationManager

    private let title: String
    private let symbolName: String
    private let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpen: Bool

    init(title: String, symbolName: String, startsOpen: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.symbolName = symbolName
        self.content = content
        _isOpen = State(initialValue: startsOpen)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : Motion.smooth) { isOpen.toggle() }
            } label: {
                HStack(spacing: Metrics.gap) {
                    Image(systemName: symbolName)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.tint)
                        .frame(width: 28)
                    Text(title)
                        .font(.headline)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                        .frame(width: 32, height: 32)
                        .insetSurface(in: ControlShape())
                }
                .padding(Metrics.margin)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable(haptic: true))
            .accessibilityValue(localization[isOpen ? .expanded : .collapsed])

            if isOpen {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Metrics.margin)
                    .padding(.top, 4)
                    .padding(.bottom, 20)
                    .transition(.opacity)
            }
        }
        // The content is cut off at the edge while the panel grows.
        // A straight edge is enough, nothing reaches into the corners, and it needs no mask while scrolling.
        .clipped()
        .glassPanel(isLong: isOpen)
    }
}
