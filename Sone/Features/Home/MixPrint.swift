import SwiftUI

/// Every mix has an offline sleeve in the active design.
struct MixPrint: View {
    @Environment(\.appDesign) private var design
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @EnvironmentObject private var localization: LocalizationManager
    let kind: MixKind?
    let number: Int?
    var playing = false

    private var place: Int {
        switch kind {
        case nil, .flow: return 0
        case .forYou: return 8
        case .forgotten: return 9
        case .daily: return 1
        case .weekly: return 2
        case .releases: return 3
        default: return MixLook.place(numbered: number ?? 1)
        }
    }

    private var symbol: String {
        switch kind {
        case nil, .flow: return playing ? "pause.fill" : "play.fill"
        case .forYou: return "heart.fill"
        case .forgotten: return "clock.arrow.circlepath"
        case .daily: return "sun.max.fill"
        case .weekly: return "safari.fill"
        case .releases: return "sparkles"
        default: return "waveform"
        }
    }

    private var stamp: L10nKey {
        switch kind {
        case nil, .flow: return .myFlow
        case .forYou: return .studioForYou
        case .forgotten: return .mixForgotten
        case .daily: return .mixDaily
        case .weekly: return .mixWeekly
        case .releases: return .mixReleases
        default: return .mixStamp
        }
    }

    var body: some View {
        let style = design.available
        let look = MixLook.of(style, place: place)
        GeometryReader { geometry in
            let side = geometry.size.width
            let radius = style == .aero ? side * 0.07 : design.tokens.coverRadius
            ZStack {
                LinearGradient(colors: [look.top.color, look.bottom.color], startPoint: .top, endPoint: .bottom)
                MixSleeve(filename: MixLook.filename(style, place: place))
                    .frame(width: side, height: side)
                if style == .aero {
                    AeroMixFace(look: look, side: side, symbol: symbol,
                                title: stampText, number: number)
                } else {
                    if place >= 4 {
                        MixFinish(design: style, look: look, cornerRadius: radius, side: side)
                    }
                    badge(style: style, look: look, side: side)
                    caption(style: style, look: look, side: side)
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private var stampText: String {
        number == nil ? localization[stamp].uppercased() : localization[stamp]
    }

    private func plate(_ look: MixLook, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(look.plate.color.opacity(reduceTransparency ? 1 : look.plateOpacity))
    }

    private func badge(style: AppDesignStyle, look: MixLook, side: CGFloat) -> some View {
        Image(systemName: symbol)
            .font(.system(size: side * 0.078, weight: .bold))
            .foregroundStyle(style == .neon ? look.top.color : look.ink.color)
            .frame(width: side * 0.15, height: side * 0.15)
            .background { plate(look, radius: side * CGFloat(look.plateRadius) * 0.9) }
            .padding(side * 0.055)
            .frame(width: side, height: side, alignment: .topLeading)
    }

    private func caption(style: AppDesignStyle, look: MixLook, side: CGFloat) -> some View {
        let radius = side * CGFloat(look.plateRadius)
        let isPrinted = style == .scrapbook || style == .blockworld
        let rim: Color = style == .neon ? look.top.color : (isPrinted ? Color.black : Color.white).opacity(0.28)
        return HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(stampText)
            if let number { Text(String(number)).monospacedDigit() }
        }
        .font(.system(size: side * 0.086, weight: .bold))
        .lineLimit(kind == .forgotten ? 2 : 1)
        .minimumScaleFactor(0.65)
        .foregroundStyle(look.ink.color)
        .padding(.horizontal, side * 0.048)
        .frame(height: side * (kind == .forgotten ? 0.22 : 0.15))
        .background { plate(look, radius: radius) }
        .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(rim, lineWidth: 0.8) }
        .padding(side * 0.055)
        .frame(width: side, height: side, alignment: .bottomLeading)
    }
}

/// Loose JPEGs beside the executable, independent of asset catalog lookup and environment tint.
private struct MixSleeve: View {
    let filename: String
    @State private var loaded: (name: String, image: UIImage)?

    var body: some View {
        let key = "mix-art/" + filename
        let image = loaded?.name == filename ? loaded?.image : ImageMemory.image(key, .card)
        Color.clear
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
            }
            .onDisappear { loaded = nil }
            .task(id: filename) {
                if let cached = ImageMemory.image(key, .card) {
                    loaded = (filename, cached)
                    return
                }
                let name = filename
                let decoded = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                    guard let path = Bundle.main.resourceURL?.appendingPathComponent(name).path,
                          let picture = UIImage(contentsOfFile: path) else { return nil }
                    let ready = CoverImageCache.decoded(picture)
                    ImageMemory.keep(ready, key, .card)
                    return ready
                }.value
                if !Task.isCancelled, let decoded { loaded = (name, decoded) }
            }
    }
}
