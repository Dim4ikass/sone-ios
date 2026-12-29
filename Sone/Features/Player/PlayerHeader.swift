import SwiftUI

private struct ClosePlayerKey: EnvironmentKey {
    static let defaultValue: (@MainActor () -> Void)? = nil
}

extension EnvironmentValues {
    var closePlayer: (@MainActor () -> Void)? {
        get { self[ClosePlayerKey.self] }
        set { self[ClosePlayerKey.self] = newValue }
    }
}

/// The player closes with a swipe down. The bar is a button as well, for everybody who cannot swipe.
/// The driving mode begins here, because both players have this bar.
struct PlayerHeader: View {
    @EnvironmentObject private var car: CarModeController
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.closePlayer) private var closePlayer

    /// The room that a floating header takes, without the safe area. Both headings fit into it, so the page does not
    /// move when a radio stream begins.
    static let barHeight: CGFloat = 52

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
        VStack(spacing: radioTitle == nil ? 8 : 5) {
            Button { closePlayer?() } label: {
                VStack(spacing: 10) {
                    Capsule()
                        .fill(Color.primary.opacity(0.35))
                        .frame(width: 38, height: 5)
                    if radioTitle == nil {
                        Text(title).font(.subheadline.weight(.semibold))
                            .modifier(PlayerTitle())
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
                .padding(.bottom, radioTitle == nil ? 8 : 0)
                .contentShape(Rectangle())
            }
            // Do not spring the title back to full size while the whole sheet moves.
            .buttonStyle(PressableButtonStyle(scale: 1))
            .accessibilityLabel(localization[.closePlayer])

            if let radioTitle {
                radioBadge(radioTitle)
                    .padding(.horizontal, 62)
                    .padding(.bottom, 4)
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

/// Contrast only under the title, leaving the cover and header layout untouched.
struct PlayerTitle: ViewModifier {
    func body(content: Content) -> some View {
        content.foregroundStyle(Color.white)
            .padding(.horizontal, 10)
            .background { Capsule().fill(Color.black.opacity(0.58)).padding(.vertical, -3) }
    }
}

/// Every scrolling portrait player lets its header float, see `PlayerScrollEdge`. `content` is told whether the cover
/// runs below the header (Neon Glass) and whether the scroll view has to bring the header itself. Landscape and focus keep
/// the header entirely outside the carousel.
struct PlayerFrame<Header: View, Content: View>: View {
    @Environment(\.appDesign) private var design
    let insets: EdgeInsets
    let coverFocus: Bool
    @ViewBuilder let header: () -> Header
    @ViewBuilder let content: (Bool, Bool) -> Content

    var body: some View {
        GeometryReader { geometry in
            let usesScrollHeader = !coverFocus && geometry.size.height > geometry.size.width
            let floats = usesScrollHeader && design == .neon
            VStack(spacing: 0) {
                if !usesScrollHeader { header().padding(.top, insets.top).zIndex(1) }
                content(floats, usesScrollHeader)
            }
        }
        .padding(.leading, insets.leading)
        .padding(.trailing, insets.trailing)
    }
}

/// The header of a scrolling player floats like the one of the settings: at rest the page begins below it, what is
/// scrolled up goes on to the edge of the display and blurs there. For Neon Glass `PlayerScreen` takes that room back, so
/// that its cover begins at the very top.
struct PlayerScrollEdge<Header: View>: ViewModifier {
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var scheme
    let enabled: Bool
    let top: CGFloat
    let header: Header
    /// Off where no cover runs below the header.
    var shadesArtwork = true

    func body(content: Content) -> some View {
        if enabled {
            content.floatingTopBar(height: top + PlayerHeader.barHeight, includesInset: true) { bar }
        } else {
            content.sheetScrollEdges()
        }
    }

    private var bar: some View {
        header
            .padding(.top, top)
            .frame(maxHeight: .infinity, alignment: .top)
            // A tap beside the buttons must not reach a control that is blurred behind the header.
            .background { Color.clear.contentShape(Rectangle()).onTapGesture {} }
            .background {
                if shadesArtwork && (design == .neon || design == .silk) {
                    // Reaches further down than the bar, so that it ends without a line.
                    Color.clear.overlay(alignment: .top) {
                        artworkShade.frame(height: top + PlayerHeader.barHeight + (design == .silk ? 12 : 32))
                    }
                    .allowsHitTesting(false)
                }
            }
    }

    /// Keeps the header readable on a bright or dark cover while the page is at rest.
    private var artworkShade: some View {
        let shade = scheme == .dark ? Color.black : Color.white
        return LinearGradient(stops: [
            .init(color: shade.opacity(design == .silk ? 0.36 : 0.56), location: 0),
            .init(color: shade.opacity(design == .silk ? 0.32 : 0.38), location: 0.62),
            .init(color: shade.opacity(0.07), location: 0.84),
            .init(color: .clear, location: 1)
        ], startPoint: .top, endPoint: .bottom)
    }
}

/// Keep the service row within reach on short screens, use spare space on tall ones.
enum PlayerSpacing {
    static let sideMargin: CGFloat = 24

    static func neonTitle(height: CGFloat) -> CGFloat { height * 0.56 }

    static func coverSide(width: CGFloat, height: CGFloat, design: AppDesignStyle) -> CGFloat {
        if design == .neon { return min(width, 560) }
        if design == .silk { return max(200, min(width, 560, height - 326)) }
        let controls: CGFloat = design.tokens.hasScales ? 398 : 388
        return max(200, min(width - sideMargin * 2, 512, height - controls))
    }

    static func extra(height: CGFloat, header: CGFloat, cover: CGFloat, design: AppDesignStyle) -> CGFloat {
        let controls: CGFloat = design == .silk ? 262 : (design == .neon ? 280 : 314)
        return min(56, max(0, height - header - cover - controls))
    }
}
