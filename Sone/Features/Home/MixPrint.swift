import SwiftUI

/// The cover of a mix in the material of the design, around the artist picture of its songs.
/// Every design keeps the badge, the play symbol and the caption at the same places.
struct MixPrint: View {
    @Environment(\.appDesign) private var design
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @EnvironmentObject private var localization: LocalizationManager
    let kind: MixKind?
    let number: Int?
    let track: Track?
    var playing = false

    private var place: Int {
        switch kind {
        case nil: return 0
        case .daily: return 1
        case .weekly: return 2
        case .releases: return 3
        default: return MixLook.place(numbered: number ?? 1)
        }
    }

    private var symbol: String {
        switch kind {
        case .daily: return "sun.max.fill"
        case .weekly: return "calendar"
        case .releases: return "sparkles"
        default: return "waveform"
        }
    }

    private var stamp: L10nKey {
        switch kind {
        case nil: return .myFlow
        case .daily: return .mixDaily
        case .weekly: return .mixWeekly
        default: return .mixStamp
        }
    }

    var body: some View {
        let style = design.available
        let look = MixLook.of(style, place: place)
        let radius = design.tokens.coverRadius
        GeometryReader { geometry in
            let side = geometry.size.width
            ZStack {
                MixBackdrop(design: style, look: look)
                picture(style: style, look: look, side: side)
                MixFinish(design: style, look: look, cornerRadius: radius, side: side)
                if kind == nil || track == nil {
                    emblem(style: style, look: look, side: side)
                }
                if style == .blockworld, kind != nil {
                    BlockCube()
                        .frame(width: side * 0.22, height: side * 0.23)
                        .padding(side * 0.06)
                        .frame(width: side, height: side, alignment: .topTrailing)
                }
                badge(style: style, look: look, side: side)
                caption(style: style, look: look, side: side)
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func picture(style: AppDesignStyle, look: MixLook, side: CGFloat) -> some View {
        let size = side * CGFloat(look.photoSide)
        let window = RoundedRectangle(cornerRadius: side * CGFloat(look.photoRadius), style: .continuous)
        let isScrapbook = style == .scrapbook
        return ZStack {
            if let track, kind != nil {
                // Aero stays free of warm tones and Neon is lit in one color, so both start from gray.
                MixPortrait(track: track)
                    .saturation(style == .aero || style == .neon ? 0 : 1)
                    .contrast(style == .neon ? 1.25 : 1)
                    .overlay { look.top.color.opacity(tint(style)) }
            } else {
                LinearGradient(colors: [look.bottom.color.opacity(0.35), look.top.color.opacity(0.55)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .frame(width: size, height: size)
        .clipShape(window)
        .overlay { window.strokeBorder(border(style, look: look), lineWidth: side * borderWidth(style)) }
        .rotationEffect(.degrees(isScrapbook ? -2.5 : 0))
        .frame(width: side, height: side, alignment: .top)
        .offset(y: side * CGFloat(look.photoTop))
    }

    private func tint(_ style: AppDesignStyle) -> Double {
        switch style {
        case .aero: return 0.28
        case .neon: return 0.38
        case .silk, .scrapbook: return 0.1
        case .milk: return 0.14
        default: return 0
        }
    }

    private func border(_ style: AppDesignStyle, look: MixLook) -> Color {
        switch style {
        case .scrapbook: return RGB(0xFBF4E7).color
        case .silk: return look.top.color
        case .blockworld: return .black
        case .aero, .milk: return .white
        default: return .clear
        }
    }

    private func borderWidth(_ style: AppDesignStyle) -> CGFloat {
        switch style {
        case .scrapbook: return 0.035
        case .milk: return 0.03
        case .aero: return 0.022
        case .blockworld: return 0.02
        case .silk: return 0.012
        default: return 0
        }
    }

    private func plate(_ look: MixLook, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(look.plate.color.opacity(reduceTransparency ? 1 : look.plateOpacity))
    }

    /// Play or pause for the flow, and the sign of a mix that has no picture yet.
    private func emblem(style: AppDesignStyle, look: MixLook, side: CGFloat) -> some View {
        Image(systemName: kind == nil ? (playing ? "pause.fill" : "play.fill") : symbol)
            .font(.system(size: side * 0.17, weight: .heavy))
            .foregroundStyle(style == .neon ? look.top.color : look.ink.color)
            .frame(width: side * 0.36, height: side * 0.36)
            .background { plate(look, radius: side * (style == .blockworld ? 0 : 0.18)) }
            .frame(width: side, height: side, alignment: .top)
            .offset(y: side * 0.22)
    }

    private func badge(style: AppDesignStyle, look: MixLook, side: CGFloat) -> some View {
        Image(systemName: symbol)
            .font(.system(size: side * 0.085, weight: .heavy))
            .foregroundStyle(style == .neon ? look.top.color : look.ink.color)
            .frame(width: side * 0.17, height: side * 0.17)
            .background { plate(look, radius: side * CGFloat(look.plateRadius) * 0.9) }
            .padding(side * 0.055)
            .frame(width: side, height: side, alignment: .topLeading)
    }

    private func caption(style: AppDesignStyle, look: MixLook, side: CGFloat) -> some View {
        let radius = side * CGFloat(look.plateRadius)
        let isPrinted = style == .scrapbook || style == .blockworld
        let rim: Color = style == .neon ? look.top.color : (isPrinted ? Color.black : Color.white).opacity(0.28)
        return HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(localization[stamp].uppercased())
            Spacer(minLength: 0)
            if let number { Text(String(number)) }
        }
        .font(.system(size: side * 0.095, weight: .heavy))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(look.ink.color)
        .padding(.horizontal, side * 0.07)
        .frame(width: side * 0.89, height: side * 0.19)
        .background { plate(look, radius: radius) }
        .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(rim, lineWidth: 0.8) }
        .padding(.bottom, side * 0.055)
        .frame(width: side, height: side, alignment: .bottom)
    }
}
