import SwiftUI

/// The player closes with a swipe down. The bar is a button as well, for everybody who cannot swipe.
/// The driving mode begins here, because both players have this bar.
struct PlayerHeader: View {
    @EnvironmentObject private var car: CarModeController
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter

    let title: String

    var body: some View {
        Button { router.isPlayerPresented = false } label: {
            VStack(spacing: 10) {
                Capsule()
                    .fill(Color.primary.opacity(0.35))
                    .frame(width: 38, height: 5)
                Text(title).font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(localization[.closePlayer])
        .overlay(alignment: .trailing) {
            RoundGlassButton(symbolName: "car.fill", title: localization[.carMode]) { car.open() }
                .padding(.trailing, Metrics.margin)
        }
    }
}
