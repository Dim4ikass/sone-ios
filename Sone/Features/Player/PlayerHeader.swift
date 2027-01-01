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
    let paper: Bool
    let more: (() -> Void)?
    let onRadioTap: (() -> Void)?

    init(title: String, radioTitle: String? = nil, paper: Bool = false,
         more: (() -> Void)? = nil, onRadioTap: (() -> Void)? = nil) {
        self.title = title
        self.radioTitle = radioTitle
        self.paper = paper
        self.more = more
        self.onRadioTap = onRadioTap
    }

    var body: some View {
        VStack(spacing: radioTitle == nil ? 8 : 5) {
            Button { closePlayer?() } label: {
                VStack(spacing: paper ? 6 : 10) {
                    Capsule()
                        .fill(Color.primary.opacity(0.35))
                        .frame(width: paper ? 32 : 38, height: paper ? 4 : 5)
                    if radioTitle == nil {
                        Text(title).font((paper ? Font.footnote : .subheadline).weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .modifier(PlayerTitle())
                            .scrollingTitle()
                    }
                }
                .padding(.horizontal, 68)
                .frame(maxWidth: .infinity)
                .padding(.top, paper ? 8 : 10)
                .padding(.bottom, radioTitle == nil ? 8 : 0)
                .frame(minHeight: paper && radioTitle == nil ? Metrics.touchTarget : nil)
                .contentShape(Rectangle())
            }
            // Do not spring the title back to full size while the whole sheet moves.
            .buttonStyle(PressableButtonStyle(scale: 1))
            .accessibilityLabel(localization[.closePlayer])

            if let radioTitle {
                radioBadge(radioTitle)
                    .padding(.horizontal, 62)
                    .padding(.bottom, 4)
                    .scrollingTitle()
            }
        }
        .overlay(alignment: .trailing) {
            Group {
                if let more {
                    RoundGlassButton(symbolName: "ellipsis", title: localization[.more], action: more)
                } else {
                    RoundGlassButton(symbolName: "car.fill", title: localization[.carMode]) { car.open() }
                }
            }
            .padding(.trailing, Metrics.margin)
        }
    }

    static func radioArtist(_ source: RadioSource?) -> ArtistLink? {
        guard let source else { return nil }
        switch source {
        case .track(_, _, let artist): return artist.flatMap(Credits.primary).map { ArtistLink(name: $0) }
        case .artist(let name, let deezerID): return ArtistLink(name: name, deezerID: deezerID)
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

/// Portrait and landscape both reserve a separate row for playback actions.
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
                if !usesScrollHeader { header().modifier(LiftControls()).padding(.top, insets.top).zIndex(1) }
                content(floats, usesScrollHeader)
            }
        }
        .padding(.leading, insets.leading)
        .padding(.trailing, insets.trailing)
    }
}

/// Keep the measured header stable while its title recedes.
struct PlayerScrollEdge<Header: View>: ViewModifier {
    @EnvironmentObject private var lift: PlayerLift
    @Environment(\.appDesign) private var design
    let enabled: Bool
    var compact = false
    let top: CGFloat
    let header: Header

    func body(content: Content) -> some View {
        if enabled {
            content.playerTopBar(compact: compact) { bar }
                .onChange(of: top, initial: true) { _, inset in
                    lift.slots.status.configure(top: inset, vinyl: design == .silk)
                }
                .onChange(of: design) { _, style in
                    lift.slots.status.configure(top: top, vinyl: style == .silk)
                }
                .onDisappear { lift.slots.status.configure(top: 0, vinyl: false) }
        } else {
            content.sheetScrollEdges()
        }
    }

    private var bar: some View {
        header.modifier(LiftControls())
            .padding(.top, top).frame(height: top + PlayerHeader.barHeight, alignment: .top)
    }
}

/// Keep the service row within reach on short screens, use spare space on tall ones.
enum PlayerSpacing {
    static let sideMargin: CGFloat = 24
    // Measured from the first line of credits through the end of the service row.
    static let controlHeight: CGFloat = 320

    /// The two button rows settle just above the lyrics heading. A minimum
    /// leaves the scroll view free to grow for long text and small screens.
    static func firstSection(_ viewport: CGFloat, bottom: CGFloat, after: CGFloat) -> CGFloat {
        max(0, viewport - max(52, bottom + 12) - after)
    }

    /// Independent of image availability: the placeholder, preview and full image share a crop.
    static func neonCrop(width: CGFloat, height: CGFloat) -> CGFloat {
        min(width * 1.22, height * 0.54, max(0, height - 276))
    }

    static func coverSide(width: CGFloat, height: CGFloat, design: AppDesignStyle) -> CGFloat {
        if design == .neon { return width }
        if design == .silk { return max(200, min(width, 560, height - 326)) }
        let controls: CGFloat = design.tokens.hasScales ? 398 : 388
        return max(200, min(width - sideMargin * 2, 512, height - controls))
    }

    static func artInset(side: CGFloat, design: AppDesignStyle) -> CGFloat {
        switch design {
        case .blockworld: return 13
        case .aero: return 6
        case .silk: return (side - SilkArc.focusLabel(side)) / 2
        default: return 0
        }
    }

    static func extra(height: CGFloat, header: CGFloat, cover: CGFloat, design: AppDesignStyle) -> CGFloat {
        let controls: CGFloat = design == .silk ? 262 : (design == .neon ? 314 : 368)
        return min(56, max(0, height - header - cover - controls))
    }
}
