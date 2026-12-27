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

/// Only the standard portrait Milk player places its header over the artwork.
/// Landscape and focus keep the controls entirely outside the carousel.
struct PlayerFrame<Header: View, Content: View>: View {
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var scheme
    let insets: EdgeInsets
    let coverFocus: Bool
    let hasRadioTitle: Bool
    @ViewBuilder let header: () -> Header
    @ViewBuilder let content: (Bool, Bool) -> Content

    var body: some View {
        GeometryReader { geometry in
            let usesScrollHeader = design == .aero && !coverFocus && !hasRadioTitle && geometry.size.height > geometry.size.width
            let floats = design == .milk && !coverFocus && geometry.size.height > geometry.size.width
            VStack(spacing: 0) {
                if !floats && !usesScrollHeader { header().padding(.top, insets.top) }
                content(floats, usesScrollHeader)
            }
            .overlay(alignment: .top) {
                if floats {
                    header()
                        .padding(.top, insets.top)
                        .padding(.bottom, 60)
                        .background {
                            let shade = scheme == .dark ? Color.black : Color.white
                            LinearGradient(stops: [
                                .init(color: shade.opacity(0.62), location: 0),
                                .init(color: shade.opacity(0.48), location: 0.44),
                                .init(color: shade.opacity(0.10), location: 0.82),
                                .init(color: .clear, location: 1)
                            ], startPoint: .top, endPoint: .bottom)
                                .allowsHitTesting(false)
                        }
                }
            }
        }
        .padding(.leading, insets.leading)
        .padding(.trailing, insets.trailing)
    }
}

struct PlayerScrollEdge<Header: View>: ViewModifier {
    let enabled: Bool
    let top: CGFloat
    let header: Header

    func body(content: Content) -> some View {
        if enabled {
            content.floatingTopBar(height: top + 52) { header.padding(.top, top) }
        } else {
            content
        }
    }
}
