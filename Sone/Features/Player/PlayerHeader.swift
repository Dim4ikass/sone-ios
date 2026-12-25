import SwiftUI

/// The player closes with a swipe down. The bar is a button as well, for everybody who cannot swipe.
/// The driving mode begins here, because both players have this bar.
struct PlayerHeader: View {
    @EnvironmentObject private var car: CarModeController
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter

    let title: String
    /// Shown in place of the generic heading while a track or artist radio stream is active.
    let radioTitle: String?
    let onRadioTap: (() -> Void)?

    init(title: String, radioTitle: String? = nil, onRadioTap: (() -> Void)? = nil) {
        self.title = title
        self.radioTitle = radioTitle
        self.onRadioTap = onRadioTap
    }

    var body: some View {
        VStack(spacing: 8) {
            Button { router.isPlayerPresented = false } label: {
                VStack(spacing: 10) {
                    Capsule()
                        .fill(Color.primary.opacity(0.35))
                        .frame(width: 38, height: 5)
                    if radioTitle == nil {
                        Text(title).font(.subheadline.weight(.semibold))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
                .padding(.bottom, radioTitle == nil ? 8 : 0)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(localization[.closePlayer])

            if let radioTitle {
                radioBadge(radioTitle)
                    .padding(.horizontal, 62)
                    .padding(.bottom, 6)
            }
        }
        .overlay(alignment: .trailing) {
            RoundGlassButton(symbolName: "car.fill", title: localization[.carMode]) { car.open() }
                .padding(.trailing, Metrics.margin)
        }
    }

    @ViewBuilder
    private func radioBadge(_ text: String) -> some View {
        let content = HStack(spacing: 6) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.tint)
            Text(text)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
        .insetSurface(in: ControlShape())
        .contentShape(ControlShape())

        if let onRadioTap {
            Button(action: onRadioTap) { content }
                .buttonStyle(.pressable)
                .accessibilityHint(localization[.goToArtist])
        } else {
            content
        }
    }
}
